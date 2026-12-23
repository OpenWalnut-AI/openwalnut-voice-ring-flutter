Pod::Spec.new do |s|
  s.name = 'openwalnut_voice_ring'
  s.version = '0.2.1'
  s.summary = 'OpenWalnut Voice Ring full client'
  s.homepage = 'https://walnut.ai'
  s.license = { :type => 'Proprietary' }
  s.author = 'Walnut'
  s.source = { :path => '.' }
  s.osx.deployment_target = "11.0"
  s.vendored_frameworks = 'VoiceRingCore.framework'
  s.dependency 'FlutterMacOS'
end
