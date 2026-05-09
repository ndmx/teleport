import MapKit
import SwiftUI

struct MapPinPicker: NSViewRepresentable {
    @Binding var coordinate: CLLocationCoordinate2D
    var onCoordinateSelected: (CLLocationCoordinate2D) -> Void

    func makeNSView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        mapView.mapType = .standard
        mapView.showsCompass = true
        mapView.showsScale = true
        mapView.showsZoomControls = true

        let region = MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 40_000,
            longitudinalMeters: 40_000
        )
        mapView.setRegion(region, animated: false)

        let click = NSClickGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.dropPin(_:)))
        mapView.addGestureRecognizer(click)

        context.coordinator.annotation.coordinate = coordinate
        mapView.addAnnotation(context.coordinator.annotation)
        return mapView
    }

    func updateNSView(_ mapView: MKMapView, context: Context) {
        context.coordinator.parent = self

        if !context.coordinator.annotation.coordinate.isClose(to: coordinate) {
            context.coordinator.annotation.coordinate = coordinate
            mapView.setCenter(coordinate, animated: true)
        }

        if !mapView.annotations.contains(where: { $0 === context.coordinator.annotation }) {
            mapView.addAnnotation(context.coordinator.annotation)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: MapPinPicker
        let annotation = MKPointAnnotation()

        init(parent: MapPinPicker) {
            self.parent = parent
            annotation.title = "Teleport"
            super.init()
        }

        @objc func dropPin(_ gesture: NSClickGestureRecognizer) {
            guard let mapView = gesture.view as? MKMapView else { return }
            let point = gesture.location(in: mapView)
            let coordinate = mapView.convert(point, toCoordinateFrom: mapView)

            annotation.coordinate = coordinate
            parent.coordinate = coordinate
            parent.onCoordinateSelected(coordinate)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard annotation === self.annotation else { return nil }

            let identifier = "TeleportPin"
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? MKMarkerAnnotationView
                ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: identifier)
            view.annotation = annotation
            view.markerTintColor = NSColor.systemTeal
            view.glyphImage = NSImage(systemSymbolName: "location.fill", accessibilityDescription: nil)
            view.canShowCallout = true
            return view
        }
    }
}

private extension CLLocationCoordinate2D {
    func isClose(to other: CLLocationCoordinate2D) -> Bool {
        abs(latitude - other.latitude) < 0.000001 && abs(longitude - other.longitude) < 0.000001
    }
}
