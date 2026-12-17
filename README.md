# iHike

An iPhone app to hike with. Import the GPX file of your route, see its
elevation profile, and see where you are on that profile while you walk.

## What it does (v0.1)

- **Import GPX files** with the + button, or open a `.gpx` file in iHike from
  the Files app, AirDrop or Mail ("Share › iHike"). Imported routes are kept in
  the app and listed on the start screen (swipe left to delete).
- **Import a Google Maps directions link** (+ › *Import Google Maps link*,
  then paste the link from Google Maps' *Share › Copy link*). Short
  `maps.app.goo.gl` links work too. The link only holds the stops, not
  Google's path, so iHike rebuilds the path between the stops with Apple Maps
  walking directions (it can differ from what Google showed; add more stops in
  Google Maps to pin it to a trail) and gets the elevations from the
  [Open-Meteo](https://open-meteo.com/en/docs/elevation-api) terrain model.
  The result is saved as a GPX route like any other. Needs an internet
  connection while importing. Links that use "Your location" as a stop can't
  be imported, because that position isn't in the link.
  *From the share sheet:* make a Shortcut that receives URLs from the share
  sheet, URL-encodes the input and opens `ihike://import?url=<encoded link>`.
- **Elevation profile** of the route: elevation over distance, with the GPX
  waypoints (stamping points, peaks, springs…) marked on it. Drag a finger over
  the chart to read the distance and elevation at any point.
- **Route summary:** total distance, ascent, descent and highest point.
- **Live position:** tap *Show my position* and a blue "You" marker appears on
  the profile. The part already walked is shaded, and the card below shows
  distance walked and to go, current elevation, and the climb and descent left.
  Upcoming waypoints show how far away they are.
- **Off-route warning** when you are more than 100 m from the track.
- **Keep screen on** switch, so the profile stays visible on the trail.

GPS needs no mobile data, so the position works offline in the mountains.

## Build and install on your iPhone

You need a Mac with **Xcode 16 or newer** and an iPhone on **iOS 17 or newer**.

1. Clone the repo and open `iHike.xcodeproj` in Xcode.
2. Select the **iHike** project in the left sidebar, then the **iHike** target,
   then the **Signing & Capabilities** tab.
3. Under **Team**, pick your Apple ID (add it with *Add an Account…* if needed).
   If Xcode complains about the bundle identifier, change
   `com.zoltanandrasi.iHike` to anything unique, e.g. `com.<yourname>.iHike`.
4. Connect the iPhone with a cable, unlock it and choose it as the run
   destination at the top of the Xcode window.
5. On the iPhone, turn on **Settings › Privacy & Security › Developer Mode**
   (the phone restarts) the first time.
6. Press **Run** (⌘R). The first time, the iPhone asks you to trust the
   developer: **Settings › General › VPN & Device Management** › your Apple ID ›
   *Trust*.

With a free Apple ID the app stops launching after 7 days; just press Run in
Xcode again to reinstall it (your routes are kept). A paid Apple Developer
Program membership removes this limit and allows TestFlight.

### Trying it in the Simulator

Run on an iPhone simulator, import `Samples/sample-hike.gpx` (drag it onto the
simulator window to put it in Files), and use **Xcode › Debug › Simulate
Location** or the simulator's **Features › Location** menu to fake a position
near the route.

## Project layout

| Path | What's in it |
| --- | --- |
| `iHike/Core/` | GPX parsing and writing, Google Maps link parsing, distance maths, elevation profile, matching a GPS position to the route. No iOS dependencies. |
| `iHike/Model/` | Route storage (Application Support/Routes), rebuilding routes from Google Maps links, and the GPS location tracker. |
| `iHike/Views/` | SwiftUI screens and the Swift Charts elevation chart. |
| `Config/Info.plist` | GPX file type registration (so "Open in iHike" works) and the `ihike://` link scheme. |
| `Tests/HikeCoreTests/` | Unit tests for `iHike/Core`. |
| `Samples/` | A synthetic sample route for testing. |

## Running the tests

The route logic is also a small Swift package, so its tests run without a
simulator, on a Mac or on Linux:

```sh
swift test
```
