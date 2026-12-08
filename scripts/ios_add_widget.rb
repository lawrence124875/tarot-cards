# iOS 桌面小工具：把 ios_extra/TarotWidget 加成 Runner 內嵌的 WidgetKit 擴充（patch_ios.sh 呼叫）。
# ios/ 由 CI flutter create 產生，所以每次建置都用 xcodeproj gem 重新加 target。
require 'xcodeproj'

proj_path = 'ios/Runner.xcodeproj'
project = Xcodeproj::Project.open(proj_path)
runner = project.targets.find { |t| t.name == 'Runner' }
abort('找不到 Runner target') unless runner
exit 0 if project.targets.any? { |t| t.name == 'TarotWidget' }

# Runner：App Group 頻道與共用的 TarotGroup.swift、entitlements
runner_group = project.main_group.find_subpath('Runner', false)
%w[TarotWidgetChannel.swift TarotGroup.swift].each do |f|
  runner.add_file_references([runner_group.new_reference(f)])
end
runner.build_configurations.each do |c|
  c.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements'
end

# 小工具 target
widget = project.new_target(:app_extension, 'TarotWidget', :ios, '17.0', nil, :swift)
group = project.main_group.new_group('TarotWidget', 'TarotWidget')
%w[TarotWidget.swift TarotGroup.swift].each do |f|
  widget.add_file_references([group.new_reference(f)])
end
group.new_reference('Info.plist')
group.new_reference('TarotWidget.entitlements')
widget.add_system_framework(%w[WidgetKit SwiftUI])
widget.build_configurations.each do |c|
  s = c.build_settings
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.lclab.tarot.TarotWidget'
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['INFOPLIST_FILE'] = 'TarotWidget/Info.plist'
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['CODE_SIGN_ENTITLEMENTS'] = 'TarotWidget/TarotWidget.entitlements'
  s['SWIFT_VERSION'] = '5.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  s['SKIP_INSTALL'] = 'YES'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
end

# 內嵌到 Runner；放在 Thin Binary 腳本之前，避免 Xcode 15+「Cycle inside Runner」
runner.add_dependency(widget)
embed = project.new(Xcodeproj::Project::Object::PBXCopyFilesBuildPhase)
embed.name = 'Embed Foundation Extensions'
embed.symbol_dst_subfolder_spec = :plug_ins
bf = embed.add_file_reference(widget.product_reference)
bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
thin = runner.build_phases.index { |p| p.respond_to?(:name) && p.name == 'Thin Binary' }
if thin
  runner.build_phases.insert(thin, embed)
else
  runner.build_phases << embed
end

project.save
puts "已加入 TarotWidget 擴充（com.lclab.tarot.TarotWidget）"
