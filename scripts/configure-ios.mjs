import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import sharp from 'sharp';

const root = process.cwd();
const plistPath = resolve(root, 'ios/App/App/Info.plist');
const iconPath = resolve(root, 'ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png');

let plist = await readFile(plistPath, 'utf8');

if (!plist.includes('<key>NSCameraUsageDescription</key>')) {
  const cameraUsage = `\t<key>NSCameraUsageDescription</key>
\t<string>Çadır Outlet, yönetim panelinde gönderi barkodlarını ve QR kodlarını okutmak için kamerayı kullanır.</string>
`;
  const closing = plist.lastIndexOf('</dict>');
  if (closing < 0) throw new Error('Info.plist root dictionary is missing');
  plist = plist.slice(0, closing) + cameraUsage + plist.slice(closing);
  console.log('Added iOS camera usage description to Info.plist');
} else {
  console.log('iOS camera usage description is already configured');
}

if (!plist.includes('CFBundleURLTypes')) {
  const urlTypes = `\t<key>CFBundleURLTypes</key>
\t<array>
\t\t<dict>
\t\t\t<key>CFBundleTypeRole</key>
\t\t\t<string>Editor</string>
\t\t\t<key>CFBundleURLName</key>
\t\t\t<string>com.cadiroutlet.app.auth</string>
\t\t\t<key>CFBundleURLSchemes</key>
\t\t\t<array>
\t\t\t\t<string>cadiroutlet</string>
\t\t\t</array>
\t\t</dict>
\t</array>
\t<key>ITSAppUsesNonExemptEncryption</key>
\t<false/>
`;
  const closing = plist.lastIndexOf('</dict>');
  plist = plist.slice(0, closing) + urlTypes + plist.slice(closing);
  await writeFile(plistPath, plist);
  console.log('Added cadiroutlet:// URL scheme and encryption declaration to Info.plist');
} else {
  console.log('Info.plist already contains CFBundleURLTypes, skipping');
}

await writeFile(plistPath, plist);

await sharp(resolve(root, 'logo.png'))
  .resize(1024, 1024, { fit: 'cover' })
  .flatten({ background: '#ffffff' })
  .png()
  .toFile(iconPath);
console.log('Generated iOS app icon from logo.png');

// Capacitor 8 ships no shared Xcode scheme; xcodebuild needs one for
// archive/export. Target UUID is stable across template regenerations.
const schemeDir = resolve(root, 'ios/App/App.xcodeproj/xcshareddata/xcschemes');
await mkdir(schemeDir, { recursive: true });
const appTargetId = '504EC3031FED79650016851F';
const buildable = `            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "${appTargetId}"
               BuildableName = "App.app"
               BlueprintName = "App"
               ReferencedContainer = "container:App.xcodeproj">;
            </BuildableReference>`;
const scheme = `<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
${buildable}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
      <MacroExpansion>
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "${appTargetId}"
            BuildableName = "App.app"
            BlueprintName = "App"
            ReferencedContainer = "container:App.xcodeproj">
         </BuildableReference>
      </MacroExpansion>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "${appTargetId}"
            BuildableName = "App.app"
            BlueprintName = "App"
            ReferencedContainer = "container:App.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "${appTargetId}"
            BuildableName = "App.app"
            BlueprintName = "App"
            ReferencedContainer = "container:App.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
`;
await writeFile(resolve(schemeDir, 'App.xcscheme'), scheme);
console.log('Created shared App.xcscheme for xcodebuild');
