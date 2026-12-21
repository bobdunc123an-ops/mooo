# Pause for iPhone
## Windows setup for iOS 17 or newer

1. Extract Pause-Windows.zip on your PC. Create a private repository at https://github.com/new with main as the default branch. Check your GitHub Actions allowance first. Mac builds consume billable minutes on private repositories once free usage runs out.
2. Click “uploading an existing file” on the empty repository. Drag the extracted .github, Pause and Pause.xcodeproj folders plus README.md together into the upload area. Verify .github/workflows/build.yml appears at the repository root before committing. If GitHub skips the dot folder, commit the other files, then use Add file → Create new file, name it .github/workflows/build.yml and paste the contents of build.yml from Notepad.
3. Commit to main. Open Actions → Build Pause → the latest run. If needed, enable Actions and choose Run workflow. After success, download Pause-iPhone under Artifacts and extract the ZIP once to get Pause.ipa. Keep the IPA for future signing.
4. Get Sideloadly from https://sideloadly.io/ and follow its current Windows prerequisite instructions. Connect your iPhone by USB, unlock it and trust the PC. Select your device, drag Pause.ipa into Sideloadly and follow its Apple Account signing prompts. Sideloadly is third-party software. Never put Apple credentials in GitHub.
5. If prompted, trust your developer profile under Settings → General → VPN & Device Management and enable Settings → Privacy & Security → Developer Mode. Restart and confirm. Free Apple signing usually requires refreshing every seven days. Reuse the same IPA and account unless you change the code.


## Optional Mac setup

Use Xcode compatible with your iPhone.

1. Unzip on your Mac and open Pause.xcodeproj.
2. In Xcode Settings → Accounts, add your Apple Account.
3. Click the blue Pause project, choose the Pause target, then Signing & Capabilities. Select your Personal Team and replace the bundle identifier with a unique value such as com.yourname.pause12345.
4. Connect your unlocked iPhone, trust the Mac, and select the iPhone as the run destination. If prompted, enable Developer Mode in Settings → Privacy & Security and restart.
5. Press Command-R. Follow any trust prompts under Settings → General → VPN & Device Management. Free personal signing normally expires after seven days. Run again from Xcode to renew.

No Userscripts installation is needed. Pause uses persistent WebKit cookies separate from Safari. Sign in directly on the service's website inside Pause. Cross-site sign-in redirects are restricted and some providers block embedded browsers. Use Safari with the original userscript if login fails. External links may leave Pause. Camera and microphone features are outside this build.

Check Instagram navigation and YouTube Shorts after sign-in. Direct Reels and Shorts should return home. On X, wait 15 seconds, continue, then check for another pause after two minutes. Changing websites can break filters. These filters do not remove every short video from regular feeds. The official apps remain unchanged.
