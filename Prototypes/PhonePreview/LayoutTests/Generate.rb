# Optional regeneration of the separate synthetic UI fixture. No release sources are changed.
require 'xcodeproj'
Dir.chdir(__dir__)
path = 'CompanionLayouts.xcodeproj'
abort 'Choose a clean directory to regenerate the test project' if File.exist?(path)
project = Xcodeproj::Project.new(path)
fixture = project.new_target(:application,'PracticeInbox',:ios,'17.0')
tests = project.new_target(:ui_test_bundle,'LayoutChecks',:ios,'17.0')
tests.add_dependency(fixture)
[fixture,tests].each do |target|
  target.build_configurations.each do |c|
    s = c.build_settings
    s['SWIFT_VERSION']='6.0'
    s['TARGETED_DEVICE_FAMILY']='1,2'
    s['IPHONEOS_DEPLOYMENT_TARGET']='17.0'
    s['SUPPORTED_PLATFORMS']='iphonesimulator'
    s['SUPPORTS_MACCATALYST']='NO'
    s['PRODUCT_BUNDLE_IDENTIFIER']="local.agenthub.layout.#{target.name}"
    s['GENERATE_INFOPLIST_FILE']='YES'
    s['PRODUCT_NAME']='$(TARGET_NAME)'
    s['CURRENT_PROJECT_VERSION']='1'
    s['MARKETING_VERSION']='0.6.0'
    if target == fixture
      s['SWIFT_ACTIVE_COMPILATION_CONDITIONS']='$(inherited) LAYOUT_SCAN_FIXTURE'
      s['INFOPLIST_KEY_UIApplicationSceneManifest_Generation']='YES'
      s['INFOPLIST_KEY_UILaunchScreen_Generation']='YES'
      s['INFOPLIST_KEY_UISupportedInterfaceOrientations']='UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeRight UIInterfaceOrientationLandscapeLeft'
    else
      s['TEST_TARGET_NAME']='PracticeInbox'
    end
  end
  target.frameworks_build_phase.files_references.each do |lib|
    lib.source_tree='SDKROOT'
    lib.path="System/Library/Frameworks/#{lib.display_name}"
  end
end
fixture.resources_build_phase.add_file_reference(project.main_group.new_file('../../MacPreview/Support/Ridge.png'))
fixture.source_build_phase.add_file_reference(project.main_group.new_file('PracticeApp.swift'))
tests.source_build_phase.add_file_reference(project.main_group.new_file('LayoutChecks.swift'))
src='../../MacPreview/Sources/MobileUI'
group=project.main_group.new_group('Synthetic inbox',src)
Dir[File.join(src,'*.swift')].sort.each do |file|
  next if ['DeviceCompanion.swift','DeviceGate.swift'].include?(File.basename(file))
  fixture.source_build_phase.add_file_reference(group.new_file(File.basename(file)))
end
fixture.source_build_phase.add_file_reference(group.new_file('../RequestCore/RequestCore.swift'))
fixture.source_build_phase.add_file_reference(group.new_file('../RequestCore/ProjectNames.swift'))
project.save
scheme=Xcodeproj::XCScheme.new
scheme.configure_with_targets(fixture,tests,launch_target:true)
scheme.save_as(path,'CompanionLayouts',true)
