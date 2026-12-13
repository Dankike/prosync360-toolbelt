# ProSync360 Tool Bag

Standalone field app for ProSync360 with two tools: **Mapper** and **Markup**. It links to the ProSync360 web app Documents.

## Clickable prototype (`index.html`)
Open the GitHub Pages link on a phone or computer. Flow: greeting screen -> new session form (name, project, description, date/time, location) -> Mapper -> Start mapping (simulated camera: aim the dot at an edge, tap + to lock nodes, dashed live length, close the loop) -> Complete -> room view with 2D, 3D, elevations and items.

The camera is simulated. The real capture needs a native ARKit app (see `ios/ProSyncMeasure.swift`).

## iOS tap-to-map (`ios/ProSyncMeasure.swift`)
SwiftUI + ARKit source (untested prototype). Create an iOS App project in Xcode 15+, replace the app file with this one, and add a camera usage description in Info.plist.

## Samples
`samples/sample_scan_Lshape.json` is a synthetic L-shaped room scan.
