Pod::Spec.new do |s|
  s.name = 'openwalnut_voice_ring'
  s.version = '0.2.1'
  s.summary = 'OpenWalnut Voice Ring full client'
  s.homepage = 'https://walnut.ai'
  s.license = { :type => 'Proprietary' }
  s.author = 'Walnut'
  s.source = { :path => '.' }
  s.ios.deployment_target = '15.0'
  s.vendored_frameworks = 'OpenWalnutVoiceRingCore.xcframework'
  s.dependency 'Flutter'
end
