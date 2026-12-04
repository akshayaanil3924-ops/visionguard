# VisionGuard mobile frontend

Flutter dashboard source for the VisionGuard prototype.

## Run

Install Flutter, then from this folder generate the platform runners and start the app:

```sh
flutter create --platforms=android,ios,web .
flutter pub get
flutter run
```

The current screens use clearly labeled demo data. The camera preview and alert list are not connected to the Python detector or Flask yet. The next integration step is to expose camera status and events through a backend API, then replace the demo repository in `lib/main.dart` with API-backed data.
