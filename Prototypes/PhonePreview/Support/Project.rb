# Rebuild in a clean source directory with the xcodeproj 1.27 gem.
# Xcode itself opens the checked-in project without Ruby or any package downloads.
require 'xcodeproj'
Dir.chdir(File.expand_path('..', __dir__))
file = 'AgentHubPhone.xcodeproj'
abort 'A project already exists. Generate a separate copy instead.' if File.exist?(file)
project = Xcodeproj::Project.new(file)
target = project.new_target(:application, 'AgentHubPhone', :ios, '17.0')
target.build_configurations.each do |config|
  settings = config.build_settings
  settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  settings['SUPPORTED_PLATFORMS'] = 'iphoneos iphonesimulator'
  settings['TARGETED_DEVICE_FAMILY'] = '1,2'
  settings['SUPPORTS_MACCATALYST'] = 'NO'
  settings['CODE_SIGN_STYLE'] = 'Automatic'
  settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.karimeldamaty.AgentHub.CompanionPreview'
  settings['PRODUCT_NAME'] = '$(TARGET_NAME)'
  settings['MARKETING_VERSION'] = '0.6.0'
  settings['CURRENT_PROJECT_VERSION'] = '7'
  settings['SWIFT_VERSION'] = '6.0'
  settings['INFOPLIST_FILE'] = 'AgentHubPhone/Info.plist'
  settings['GENERATE_INFOPLIST_FILE'] = 'NO'
  settings['ASSETCATALOG_COMPILER_APPICON_NAME'] = 'AppIcon'
  settings['ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME'] = 'AccentColor'
  settings['ENABLE_PREVIEWS'] = 'YES'
end
group = project.main_group.new_group('AgentHubPhone','AgentHubPhone')
target.source_build_phase.add_file_reference(group.new_file('AgentHubPhone.swift'))
group.new_file('Info.plist')
target.resources_build_phase.add_file_reference(group.new_file('Assets.xcassets'))
src = '../MacPreview/Sources/MobileUI'
common = project.main_group.new_group('Shared companion',src)
Dir[File.join(src,'*.swift')].sort.each do |path|
  target.source_build_phase.add_file_reference(common.new_file(File.basename(path)))
end
target.source_build_phase.add_file_reference(common.new_file('../RequestCore/RequestCore.swift'))
target.source_build_phase.add_file_reference(common.new_file('../RequestCore/ProjectNames.swift'))
notices = project.main_group.new_file('../MacPreview/Support/Licenses')
notices.last_known_file_type = 'folder'
target.resources_build_phase.add_file_reference(notices)
target.resources_build_phase.add_file_reference(project.main_group.new_file('../MacPreview/Support/Ridge.png'))
target.frameworks_build_phase.files_references.each do |lib|
  lib.source_tree = 'SDKROOT'
  lib.path = "System/Library/Frameworks/#{lib.display_name}"
end
project.save
scheme = Xcodeproj::XCScheme.new
scheme.configure_with_targets(target,nil,launch_target:true)
scheme.save_as(file,'AgentHubPhone',true)
