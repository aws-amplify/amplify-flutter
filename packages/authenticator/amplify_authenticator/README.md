# amplify_authenticator

The Amplify Flutter Authenticator simplifies the process of authenticating users by providing a fully-customizable flow which just works. Simply wrap your app's authenticated route in an Authenticator component and the process of authenticating users and managing login sessions is handled for you.

## Example

See the [example](https://github.com/aws-amplify/amplify-flutter/tree/main/packages/authenticator/amplify_authenticator/example) which showcases many of the customizations available.

## Getting Started

To get started, add the Authenticator to a project which has the [Auth category](https://docs.amplify.aws/lib/auth/getting-started/q/platform/flutter/) configured.

```yaml
dependencies:
  amplify_auth_cognito: ^2.0.0
  amplify_authenticator: ^2.0.0
  amplify_flutter: ^2.0.0
  material_ui: ^1.11.1
```

Then, wrap your app's logged in component with an `Authenticator` widget, and you're good to go. You can use the `SignOutButton` to sign out the user from anywhere in your app.

> Remember to call `Amplify.configure` with your configuration - the Authenticator will not load until you call this method.

```dart
import 'package:amplify_auth_cognito/amplify_auth_cognito.dart';
import 'package:amplify_authenticator/amplify_authenticator.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'amplify_outputs.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  _MyAppState createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    _configureAmplify();
  }

  Future<void> _configureAmplify() async {
    try {
      await Amplify.addPlugin(AmplifyAuthCognito());
      await Amplify.configure(amplifyConfig);
    } on Exception catch (e) {
      print('Could not configure Amplify: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Authenticator(
      child: MaterialApp(
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        builder: Authenticator.builder(),
        home: const LoggedInScreen(),
      ),
    );
  }
}

class LoggedInScreen extends StatelessWidget {
  const LoggedInScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          children: const [
            Text('Logged In'),
            SignOutButton(),
          ],
        ),
      ),
    );
  }
}
```

### Theming

The Authenticator reads `Theme` and `ThemeData` from `package:material_ui`, so a theme set with `package:flutter/material.dart` does not apply to it. Build your `MaterialApp` and theme with `package:material_ui/material_ui.dart`.

`MaterialUiCompatibilityBridge` works in the other direction: it passes a `material_ui` theme to descendant widgets that still use `package:flutter/material.dart`. The bridge is [deprecated and intended only for migration](https://pub.dev/packages/material_ui#migrating-existing-code-to-this-package).

## Setting up & Troubleshooting AutoFill

`Authenticator` provides built-in `AutoFill` features for the generated `Forms`. Some additional configurations could be necessary to provide the best user experience and ensure your app fully supports password autofill.

Please refer to the [official documentation](https://api.flutter.dev/flutter/material/TextField/autofillHints.html) for the configuration steps and how to troubleshoot this feature.

### AutoFillHints Platform Support

The following `AutoFillHints` have been implemented for the `Authenticator` package.

| AutoFillHint      | iOS | Android | Web |
| ----------------- | :-: | :-----: | :-: |
| birthday          | ❌  |   ✅    | ✅  |
| countryName       | ✅  |   ✅    | ✅  |
| email             | ✅  |   ✅    | ✅  |
| familyName        | ✅  |   ✅    | ✅  |
| fullStreetAddress | ✅  |   ✅    | ✅  |
| gender            | ❌  |   ✅    | ✅  |
| givenName         | ✅  |   ✅    | ✅  |
| middleName        | ✅  |   ✅    | ✅  |
| name              | ✅  |   ✅    | ✅  |
| newPassword       | ✅  |   ✅    | ✅  |
| newUsername       | ❌  |   ✅    | ❌  |
| nickname          | ✅  |   ❌    | ✅  |
| oneTimeCode       | ✅  |   ✅    | ✅  |
| password          | ✅  |   ✅    | ✅  |
| telephoneNumber   | ✅  |   ✅    | ✅  |
| username          | ✅  |   ✅    | ✅  |

Supported Hints are automatically translated to their platform-specific equivalent. Otherwise, the hint string will be used as-is.
