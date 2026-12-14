# Firebase setup for VisionGuard

This guide describes the Firebase connection for the VisionGuard Flutter web dashboard running in Chrome and the existing local Python AI backend.

Planned split:

- Firebase Authentication: owner sign-in.
- Cloud Firestore: event records and camera/app settings.
- Cloud Storage: event snapshots and short video clips.
- Firebase Cloud Messaging (FCM): browser push notifications.
- Python/OpenCV/YOLO: keep processing video in the current VisionGuard backend.
- SQLite: retain as a local fallback; keep high-rate crowd samples local or upload summarized readings only.

## 1. Prepare the computer

Open VS Code and make sure you have Node.js/npm, Flutter, and the existing Python environment available in a VS Code PowerShell terminal:

```powershell
node --version
npm --version
flutter --version
dart --version
```

If a command is not recognized, install that tool and restart VS Code before continuing.

## 2. Create a Firebase project

1. Go to the [Firebase Console](https://console.firebase.google.com/) and sign in with your Google account.
2. Select **Create a project** and enter a name such as `VisionGuard`.
3. Analytics is optional for this demo; you can leave it off.
4. Finish project creation and open **Project settings** (gear icon).
5. Copy the **Project ID** somewhere safe. It is an identifier, not a password.

## 3. Register the Chrome web app

1. In the project overview, choose **Add app** and select the Web icon (`</>`).
2. Enter the nickname `visionguard-web`.
3. You do not need to enable Firebase Hosting just to run Flutter in Chrome locally.
4. Finish registration. FlutterFire will generate the app configuration in a later step.

## 4. Enable email and password sign-in

1. In the console, open **Authentication**.
2. Select **Get started** if shown.
3. Open **Sign-in method** (sometimes shown under **Security**).
4. Choose **Email/Password**, turn on the first Email/Password option, and save.
5. Do not enable public account creation unless you want anyone with the app to make an account. For an owner-only demo, add your user from **Authentication > Users > Add user** once this option is available.

The VisionGuard login now uses Firebase Authentication. Create the owner account under **Authentication > Users > Add user**.

## 5. Create Firestore in locked mode

1. Open **Databases & Storage > Firestore Database**.
2. Select **Create database** and use **Standard edition**.
3. Choose a location near your users and backend. Pick carefully because a database location generally cannot be changed later.
4. Select **Production mode** / locked rules, then create the database.

Production mode denies browser reads and writes until we add rules. Keep it locked for now; do not publish rules that allow all users to read or write every event. Firebase documents production mode as denying client access while authenticated server SDKs can still access Firestore. [Firestore setup and modes](https://firebase.google.com/docs/firestore/quickstart?platform=flutter)

## 6. Set up Cloud Storage for snapshots and clips

1. In **Databases & Storage > Storage**, choose **Get started**.
2. Choose a bucket location near Firestore and the backend, then finish with locked/default rules.
3. Cloud Storage for Firebase currently requires the **Blaze pay-as-you-go** plan. Review billing before enabling it, and set budget alerts in Google Cloud Billing. [Cloud Storage setup and plan requirement](https://firebase.google.com/docs/storage/flutter/start?hl=en)
4. Do not upload camera videos until authentication and storage rules are in place. The service account/backend and Flutter app must receive only the access they need.

Store media files in Storage; keep Firestore documents small and store a media path/URL in the event record.

## 7. Enable web push notifications

1. Open **Project settings > Cloud Messaging**.
2. Under **Web configuration > Web Push certificates**, choose **Generate key pair**.
3. Save the public VAPID key privately for the app configuration. It is not the Admin private key.
4. Web push needs notification permission and a Firebase messaging service worker named `firebase-messaging-sw.js` at the web app root. We will add the correct service worker after FlutterFire generates the project config. [FCM web setup](https://firebase.google.com/docs/cloud-messaging/flutter/get-started?authuser=117)

Chrome supports notifications on localhost for development. A deployed web app must use HTTPS, and the browser user must grant notification permission.

## 8. Configure FlutterFire in the Flutter project

The Firebase CLI and FlutterFire CLI use your Google login to register/configure the web app. From a VS Code PowerShell terminal:

```powershell
npm install -g firebase-tools
firebase login
dart pub global activate flutterfire_cli
```

If `flutterfire` is not recognized after activation, restart VS Code and try again. Then configure the project:

```powershell
Set-Location C:\visionguard\visionguard_app
flutterfire configure --project YOUR_PROJECT_ID --platforms web
```

Replace `YOUR_PROJECT_ID` with the Project ID from Step 2. Select the registered `visionguard-web` app if prompted. This creates `lib/firebase_options.dart` with public project identifiers. It is not an Admin key. The official FlutterFire workflow is documented [here](https://firebase.google.com/docs/flutter/setup?hl=en&platform=web).

Install the Flutter plugins after configuration:

```powershell
flutter pub add firebase_core firebase_auth cloud_firestore firebase_storage firebase_messaging
flutterfire configure --project YOUR_PROJECT_ID --platforms web
```

The app source then needs Firebase initialization, replacing demo login with Firebase Auth, reading authorized event records, and registering an FCM token. Package installation and configuration do not implement those flows by themselves.

## 9. Create a private backend service account

1. In Firebase Console, open **Project settings > Service accounts**.
2. Choose **Generate new private key** and confirm.
3. Save the downloaded JSON outside `C:\visionguard`, for example `C:\Users\User\Documents\private-credentials\visionguard-admin.json`.
4. Do not paste it into chat, upload it to GitHub, put it in the Flutter app, or add it to the project folder. This key grants privileged server access.
5. In the VS Code terminal used to start the backend, set the path and project ID:

```powershell
$env:GOOGLE_APPLICATION_CREDENTIALS = "C:\Users\User\Documents\private-credentials\visionguard-admin.json"
$env:FIREBASE_PROJECT_ID = "YOUR_PROJECT_ID"
```

6. Install the server SDK in the project virtual environment:

```powershell
Set-Location C:\visionguard
.\venv\Scripts\python.exe -m pip install firebase-admin
```

7. Start the backend in that same terminal so it inherits those environment variables:

```powershell
.\venv\Scripts\python.exe server.py
```

The Python Admin SDK uses this private credential for trusted server tasks, such as writing Firestore records, uploading media, verifying Firebase ID tokens, and sending FCM messages. [Firebase Admin setup](https://firebase.google.com/docs/admin/setup/)

## 10. Finish backend event sync and push setup

The Flutter app is configured for Firebase Auth, Firestore event reads, and browser FCM token registration. The Python backend mirrors new local events to Firestore and sends push messages when its Firebase environment is configured. To finish:

1. In **Authentication > Users**, copy the owner's **UID**.
2. In **Firestore > Rules**, publish the contents of `firestore.rules` from this project. The Python Admin SDK bypasses these client rules; signed-in users can read only their own events and manage their own notification device tokens.
3. In the backend terminal, set the service-account JSON path, project ID (`visionguard-bc2e8`), and owner UID before starting `server.py`. Set the owner UID as `$env:FIREBASE_OWNER_UID = "PASTE_OWNER_UID_HERE"`.
4. In **Project settings > Cloud Messaging > Web Push certificates**, generate a key pair. Start Chrome with `--dart-define=VG_FIREBASE_VAPID_KEY=YOUR_PUBLIC_VAPID_KEY` so the browser can register for push.
5. Snapshots and clips remain local because Cloud Storage has not been enabled. Firestore stores event metadata only.
6. To verify cloud alerts, start the backend, run a sample video, and confirm a new event appears in Firestore under `users/{owner UID}/events`. Allow notifications in Chrome for push testing.

Never paste or commit the service-account JSON or its private key. The Firebase Web API configuration and public VAPID key are not Admin credentials.
