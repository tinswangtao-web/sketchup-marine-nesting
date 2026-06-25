require 'fileutils'

ROOT = File.expand_path('..', __dir__)
VERSION_FILE = File.join(ROOT, 'marine_plywood_nesting', 'version.rb')
DIST_DIR = File.join(ROOT, 'dist')
PACKAGE_DIR = File.join(DIST_DIR, 'package')

version_source = File.read(VERSION_FILE)
version = version_source[/VERSION = '([^']+)'/, 1] || abort('Cannot read VERSION')
rbz_path = File.join(DIST_DIR, "marine_plywood_nesting-#{version}.rbz")

FileUtils.rm_rf(PACKAGE_DIR)
FileUtils.mkdir_p(PACKAGE_DIR)
FileUtils.cp(File.join(ROOT, 'marine_plywood_nesting.rb'), PACKAGE_DIR)
FileUtils.cp_r(File.join(ROOT, 'marine_plywood_nesting'), PACKAGE_DIR)
FileUtils.rm_f(rbz_path)

Dir.chdir(PACKAGE_DIR) do
  entries = Dir.children('.').sort
  expected = ['marine_plywood_nesting', 'marine_plywood_nesting.rb']
  abort("Unexpected package entries: #{entries.inspect}") unless entries == expected

  system('zip', '-qr', rbz_path, *expected) || abort('zip failed')
end

puts rbz_path
