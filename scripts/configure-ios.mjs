import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import sharp from 'sharp';

const root = process.cwd();
const plistPath = resolve(root, 'ios/App/App/Info.plist');
const iconPath = resolve(root, 'ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png');

let plist = await readFile(plistPath, 'utf8');

if (!plist.includes('<key>NSCameraUsageDescription</key>')) {
  const cameraUsage = `\t<key>NSCameraUsageDescription</key>
\t<string>Çadır Outlet, gönderilecek kıyafetlerin fotoğraflarını çekmek ve yönetim panelinde gönderi barkodlarını ve QR kodlarını okutmak için kamerayı kullanır.</string>
`;
  const closing = plist.lastIndexOf('</dict>');
  if (closing < 0) throw new Error('Info.plist root dictionary is missing');
  plist = plist.slice(0, closing) + cameraUsage + plist.slice(closing);
  console.log('Added iOS camera usage description to Info.plist');
} else {
  console.log('iOS camera usage description is already configured');
}

if (!plist.includes('<key>NSPhotoLibraryUsageDescription</key>')) {
  const closing = plist.lastIndexOf('</dict>');
  if (closing < 0) throw new Error('Info.plist root dictionary is missing');
  const libraryUsage = `\t<key>NSPhotoLibraryUsageDescription</key>
\t<string>Çadır Outlet, kıyafet fotoğrafları ve bildirim ekleri için sizin seçtiğiniz fotoğrafları yükler.</string>
`;
  plist = plist.slice(0, closing) + libraryUsage + plist.slice(closing);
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
               ReferencedContainer = "container:App.xcodeproj">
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

const launchArtwork = await sharp(resolve(root, 'icon-maskable-512.png'))
  .resize(460, 460)
  .flatten({ background: '#101010' })
  .extend({ top: 1136, bottom: 1136, left: 1136, right: 1136, background: '#101010' })
  .png()
  .toBuffer();
const launchDir = resolve(root, 'ios/App/App/Assets.xcassets/Splash.imageset');
const launchCatalog = JSON.parse(await readFile(resolve(launchDir, 'Contents.json'), 'utf8'));
await Promise.all(launchCatalog.images.map(({ filename }) => writeFile(resolve(launchDir, filename), launchArtwork)));

await writeFile(resolve(root, 'ios/App/App/PrivacyInfo.xcprivacy'), `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>NSPrivacyTracking</key><false/>
  <key>NSPrivacyTrackingDomains</key><array/>
  <key>NSPrivacyAccessedAPITypes</key><array/>
</dict>
</plist>
`);

const projectPath = resolve(root, 'ios/App/App.xcodeproj/project.pbxproj');
let project = await readFile(projectPath, 'utf8');
if (!project.includes('PrivacyInfo.xcprivacy')) {
  const resourceId = '878FAD7803A44B3EA04BD3C1';
  const fileId = 'D722B363985A4A66A9F76142';
  const insert = (anchor, entry) => {
    if (!project.includes(anchor)) throw new Error('Capacitor iOS project structure changed: ' + anchor);
    project = project.replace(anchor, anchor + entry);
  };
  insert('/* Begin PBXBuildFile section */', `\n\t\t${resourceId} /* PrivacyInfo.xcprivacy in Resources */ = {isa = PBXBuildFile; fileRef = ${fileId}; };`);
  insert('/* Begin PBXFileReference section */', `\n\t\t${fileId} /* PrivacyInfo.xcprivacy */ = {isa = PBXFileReference; lastKnownFileType = text.xml; path = PrivacyInfo.xcprivacy; sourceTree = "<group>"; };`);
  insert('504EC3071FED79650016851F /* AppDelegate.swift */,', `\n\t\t\t\t${fileId} /* PrivacyInfo.xcprivacy */,`);
  insert('504EC30F1FED79650016851F /* Assets.xcassets in Resources */,', `\n\t\t\t\t${resourceId} /* PrivacyInfo.xcprivacy in Resources */,`);
  await writeFile(projectPath, project);
}
