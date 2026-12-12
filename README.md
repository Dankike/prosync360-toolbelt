# ProSync360 Tool Belt

Standalone field tools that link to the ProSync360 web app Documents.

## Room Mapper (`index.html`)
Open the GitHub Pages link on a phone or computer. Import a scan JSON (see `samples/`), edit the room, add devices and runs, view studs and code checks, and export a BOM CSV.

## iOS tap-to-map (`ios/ProSyncMeasure.swift`)
SwiftUI + ARKit source (untested prototype). Create an iOS App project in Xcode 15+, replace the app file with this one, and add a camera usage description in Info.plist. It exports a JSON file the Room Mapper imports.

## Samples
`samples/sample_scan_Lshape.json` is a synthetic L-shaped room for testing the import.
