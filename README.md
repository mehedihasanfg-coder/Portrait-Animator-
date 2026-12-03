# Portrait Animator

A native SwiftUI iOS app using Apple Vision face landmarks to animate a selected portrait with 3D-style movement and eye blinking.

## Features
- Select a photo from the iPhone Photos library.
- Detect faces and eye landmarks on-device with Vision.
- Animate left/right and up/down movement.
- Simulate blinking with start/stop controls.
- Bengali interface labels.

## Requirements
- iOS 16.0 or later
- Xcode 15 or later
- macOS for building and signing native iOS apps

## Generate the Xcode project
This repository uses XcodeGen to generate the project file:

    brew install xcodegen
    xcodegen generate
    open PortraitAnimator.xcodeproj

Select an iPhone simulator or a connected iPhone in Xcode and build/run.

## GitHub Actions
The workflow builds the app for the iOS Simulator without code signing and uploads the compiled app as an artifact. This verifies compilation; it is not a directly installable signed iPhone IPA.

To install on a physical iPhone, open the generated project on a Mac, select your Apple development team under Signing & Capabilities, then build to your device. A free Apple ID can be used for personal device testing, subject to Apple's provisioning limits.

## Privacy
The selected photo is processed locally using Apple's Vision framework. The app does not upload the photo to a server.
