require_relative "lib/screenshotcenter/version"

Gem::Specification.new do |s|
  s.name        = "screenshotcenter"
  s.version     = ScreenshotCenter::VERSION
  s.summary     = "Ruby SDK for the ScreenshotCenter API"
  s.description = "Capture web screenshots, PDFs, HTML snapshots, and videos at scale."
  s.homepage    = "https://screenshotcenter.com"
  s.license     = "MIT"

  s.authors = ["ScreenshotCenter"]
  s.email   = ["support@screenshotcenter.com"]

  s.required_ruby_version = ">= 2.5"
  s.files         = Dir["lib/**/*", "LICENSE", "README.md"]
  s.require_paths = ["lib"]

  s.add_development_dependency "minitest", "~> 5.15.0"
end
