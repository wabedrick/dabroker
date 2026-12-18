import 'package:firebase_core/firebase_core.dart';

/// Firebase settings for the Android app `com.dabroker.app`, copied from the
/// project's `google-services.json`. They identify the Firebase project and
/// ship inside every copy of the app, so they are not secrets; sending pushes
/// needs the server's private service account key.
///
/// Set to null to switch push notifications off.
// Nullable on purpose: null is the off switch.
// ignore: unnecessary_nullable_for_final_variable_declarations
const FirebaseOptions? androidFirebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyCSrIB_R_62F6H59d69kc68DDsfiR6uh3A',
  appId: '1:658454202714:android:16ac96da6df8b575e94b63',
  messagingSenderId: '658454202714',
  projectId: 'dabroker',
  storageBucket: 'dabroker.firebasestorage.app',
);
