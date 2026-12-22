Pod::Spec.new do |s|
  s.name = 'iz16_protected'
  s.version = '0.2.1'
  s.summary = 'IZ16 full client'
  s.homepage = 'https://walnut.ai'
  s.license = { :type => 'Proprietary' }
  s.author = 'Walnut'
  s.source = { :path => '.' }
  s.ios.deployment_target = '15.0'
  s.vendored_frameworks = 'IZ16Core.xcframework'
  s.dependency 'Flutter'
end
