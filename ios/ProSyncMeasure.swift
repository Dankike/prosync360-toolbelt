// ProSyncMeasure.swift  (Prosync360 tap-to-map prototype)
// iPhone, iOS 16+, Xcode 15+. Add NSCameraUsageDescription to Info.plist.
// Works on any ARKit iPhone; LiDAR models get better surface detection.
import SwiftUI
import RealityKit
import ARKit

@main struct ProSyncMeasureApp: App { var body: some Scene { WindowGroup { ContentView() } } }

final class MapModel: NSObject, ObservableObject, ARSessionDelegate {
    @Published var points: [SIMD3<Float>] = []
    @Published var closed = false
    @Published var ceiling: Float? = nil
    @Published var hint = "Aim the dot at a floor corner, then tap +"
    @Published var measuringHeight = false
    @Published var exportURL: URL?
    weak var arView: ARView?
    var planes: [UUID: ARPlaneAnchor] = [:]
    var reticle = ModelEntity(mesh: .generateSphere(radius: 0.008), materials: [SimpleMaterial(color: .white, isMetallic: false)])
    let anchor = AnchorEntity(world: .zero)
    enum Snap { case none, edge, point, axis }
    var lastSnap = Snap.none
    var candidatePoint: SIMD3<Float>?

    func start(_ v: ARView) {
        arView = v
        let c = ARWorldTrackingConfiguration()
        c.planeDetection = [.horizontal, .vertical]
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) { c.sceneReconstruction = .mesh }
        v.session.delegate = self
        v.session.run(c)
        v.scene.addAnchor(anchor); anchor.addChild(reticle)
        _ = v.scene.subscribe(to: SceneEvents.Update.self) { [weak self] _ in self?.tick() }
    }
    func session(_ s: ARSession, didAdd a: [ARAnchor]) { for p in a.compactMap({ $0 as? ARPlaneAnchor }) { planes[p.identifier] = p } }
    func session(_ s: ARSession, didUpdate a: [ARAnchor]) { for p in a.compactMap({ $0 as? ARPlaneAnchor }) { planes[p.identifier] = p } }

    // MARK: snapping
    func tick() {
        guard let v = arView,
              let hit = v.raycast(from: v.center, allowing: .estimatedPlane, alignment: .any).first else { candidatePoint = nil; return }
        var p = SIMD3<Float>(hit.worldTransform.columns.3.x, hit.worldTransform.columns.3.y, hit.worldTransform.columns.3.z)
        var kind = Snap.none
        if !measuringHeight, let f = points.first { p.y = f.y }                    // keep corners on the floor
        if !measuringHeight, let q = edgeSnap(p) { p = q; kind = .edge }          // wall/floor or wall/wall seam
        if !measuringHeight, let near = points.first(where: { simd_distance($0, p) < 0.07 }) { p = near; kind = .point } // close loop
        else if !measuringHeight, kind != .edge, let q = axisLock(p) { p = q; kind = .axis } // horizontal / vertical lock
        candidatePoint = p; lastSnap = kind
        reticle.position = p
        reticle.model?.materials = [SimpleMaterial(color: kind == .none ? .white : kind == .edge ? .green : kind == .point ? .orange : .cyan, isMetallic: false)]
        let msg = kind == .edge ? "Locked to edge" : kind == .point ? "Locked to first point: tap + to close" : kind == .axis ? "Locked straight" : "Move to a corner or edge"
        if hint != msg && !measuringHeight { DispatchQueue.main.async { self.hint = msg } }
    }
    // Plane = point c, unit normal n (local Y of a plane anchor)
    func plane(_ a: ARPlaneAnchor) -> (c: SIMD3<Float>, n: SIMD3<Float>) {
        let t = a.transform, m = t * SIMD4<Float>(a.center.x, a.center.y, a.center.z, 1)
        return (SIMD3(m.x, m.y, m.z), simd_normalize(SIMD3(t.columns.1.x, t.columns.1.y, t.columns.1.z)))
    }
    func edgeSnap(_ p: SIMD3<Float>) -> SIMD3<Float>? {
        let near = planes.values.map(plane).filter { abs(simd_dot($0.n, p - $0.c)) < 0.07 }
        var best: (SIMD3<Float>, Float)?
        for i in 0..<near.count { for j in (i+1)..<near.count {
            let n1 = near[i].n, n2 = near[j].n
            if abs(simd_dot(n1, n2)) > 0.9 { continue }                       // parallel planes
            let u = simd_cross(n1, n2), d1 = simd_dot(n1, near[i].c), d2 = simd_dot(n2, near[j].c)
            let x0 = (d1 * simd_cross(n2, u) + d2 * simd_cross(u, n1)) / simd_dot(u, u)
            let uh = simd_normalize(u), q = x0 + uh * simd_dot(p - x0, uh)
            let dist = simd_distance(p, q)
            if dist < 0.07, dist < (best?.1 ?? .greatestFiniteMagnitude) { best = (q, dist) }
        } }
        return best?.0
    }
    func axisLock(_ p: SIMD3<Float>) -> SIMD3<Float>? {
        guard let last = points.last, points.count >= 1 else { return nil }
        let ref: SIMD3<Float> = points.count >= 2 ? simd_normalize(points[1] - points[0]) : SIMD3(1, 0, 0)
        guard points.count >= 2 else { return nil }
        let d = SIMD3(p.x - last.x, 0, p.z - last.z), len = simd_length(d); if len < 0.1 { return nil }
        let perp = SIMD3<Float>(-ref.z, 0, ref.x)
        for axis in [ref, perp] {
            let along = simd_dot(d, axis), ang = acos(min(1, abs(along) / len))
            if ang < 4 * .pi / 180 { return SIMD3(last.x + axis.x * along, p.y, last.z + axis.z * along) }
        }
        return nil
    }

    // MARK: actions
    func add() {
        guard let p = candidatePoint else { hint = "Surface not found. Move the phone slowly."; return }
        if measuringHeight, let f = points.first { ceiling = abs(p.y - f.y); measuringHeight = false; hint = String(format: "Ceiling %.2f m", ceiling!); return }
        if lastSnap == .point, points.count >= 3 { closed = true; hint = "Room closed. Tap Height, then Export"; redraw(); return }
        points.append(p); redraw()
        hint = points.count == 1 ? "Move to the next corner and tap +" : "Keep going. Tap Close when you are back at the start"
    }
    func undo() { if !points.isEmpty { points.removeLast(); closed = false; redraw() } }
    func close() { if points.count >= 3 { closed = true; redraw() } }
    func startHeight() { measuringHeight = true; hint = "Aim at the ceiling above the first corner, tap +" }
    func redraw() {
        anchor.children.filter { $0 !== reticle }.forEach { $0.removeFromParent() }
        for p in points { let e = ModelEntity(mesh: .generateSphere(radius: 0.012), materials: [SimpleMaterial(color: .yellow, isMetallic: false)]); e.position = p; anchor.addChild(e) }
        let n = points.count, segs = closed ? n : max(0, n - 1)
        for i in 0..<segs {
            let a = points[i], b = points[(i + 1) % n], len = simd_distance(a, b)
            let e = ModelEntity(mesh: .generateBox(size: [0.008, 0.008, len]), materials: [SimpleMaterial(color: .cyan, isMetallic: false)])
            e.position = (a + b) / 2; e.look(at: b, from: e.position, relativeTo: nil); anchor.addChild(e)
        }
    }
    var lengths: [String] {
        let n = points.count, segs = closed ? n : max(0, n - 1)
        return (0..<segs).map { i in String(format: "Wall %d: %.2f m (%.1f ft)", i + 1, simd_distance(points[i], points[(i+1) % n]), simd_distance(points[i], points[(i+1) % n]) * 3.28084) }
    }

    // Same JSON shape the Prosync360 Mapper imports (RoomPlan-style walls)
    func export() {
        let n = points.count, H = ceiling ?? 2.44, segs = closed ? n : n - 1
        guard segs >= 1 else { return }
        var walls: [[String: Any]] = []
        for i in 0..<segs {
            let a = points[i], b = points[(i + 1) % n], len = simd_distance(a, b), u = simd_normalize(SIMD3(b.x - a.x, 0, b.z - a.z)), c = (a + b) / 2
            walls.append(["transform": [u.x, 0, u.z, 0, 0, 1, 0, 0, -u.z, 0, u.x, 0, c.x, a.y + H / 2, c.z, 1],
                          "dimensions": [len, H, 0.1], "category": [String: Any]()])
        }
        let data = try? JSONSerialization.data(withJSONObject: ["walls": walls, "doors": [], "windows": [], "openings": [], "objects": []])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("prosync360-room.json")
        if let data = data { try? data.write(to: url); DispatchQueue.main.async { self.exportURL = url } }
    }
}

struct ARContainer: UIViewRepresentable {
    let model: MapModel
    func makeUIView(context: Context) -> ARView { let v = ARView(frame: .zero); model.start(v); return v }
    func updateUIView(_ v: ARView, context: Context) {}
}

struct ContentView: View {
    @StateObject var m = MapModel()
    var body: some View {
        ZStack {
            ARContainer(model: m).ignoresSafeArea()
            Image(systemName: "plus").foregroundColor(.white.opacity(0.7))
            VStack {
                Text(m.hint).padding(8).background(.black.opacity(0.6)).foregroundColor(.white).cornerRadius(8).padding(.top, 50)
                ScrollView { VStack(alignment: .leading) { ForEach(m.lengths, id: \.self) { Text($0).font(.caption).foregroundColor(.white) } } }
                    .frame(maxHeight: 90).padding(.horizontal)
                Spacer()
                HStack(spacing: 14) {
                    Button("Undo") { m.undo() }
                    Button("Close") { m.close() }
                    Button(action: { m.add() }) { Image(systemName: "plus.circle.fill").font(.system(size: 54)) }
                    Button("Height") { m.startHeight() }
                    if let url = m.exportURL { ShareLink(item: url) { Text("Share") } } else { Button("Export") { m.export() } }
                }.padding().background(.black.opacity(0.6)).foregroundColor(.white).cornerRadius(14).padding(.bottom, 20)
            }
        }
    }
}
