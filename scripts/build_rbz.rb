require 'fileutils'

ROOT = File.expand_path('..', __dir__)
VERSION_FILE = File.join(ROOT, 'marine_plywood_nesting', 'version.rb')
LOADER_FILE = File.join(ROOT, 'marine_plywood_nesting.rb')
SUPPORT_DIR = File.join(ROOT, 'marine_plywood_nesting')
DIST_DIR = File.join(ROOT, 'dist')
PACKAGE_DIR = File.join(DIST_DIR, 'package')
ALLOWED_EXTENSIONS = ['.rb', '.html', '.css', '.js', '.md'].freeze

version_source = File.read(VERSION_FILE)
version = version_source[/VERSION = '([^']+)'/, 1] || abort('Cannot read VERSION')
loader_source = File.read(LOADER_FILE)
abort('Root loader does not use support VERSION') unless loader_source.include?('EXTENSION.version = VERSION')
rbz_path = File.join(DIST_DIR, "marine_plywood_nesting-#{version}.rbz")

FileUtils.rm_rf(PACKAGE_DIR)
FileUtils.mkdir_p(PACKAGE_DIR)
FileUtils.cp(LOADER_FILE, PACKAGE_DIR)
Dir[File.join(SUPPORT_DIR, '**/*')].sort.each do |source|
  next if File.directory?(source)

  extension = File.extname(source)
  abort("Unexpected package file type: #{source}") unless ALLOWED_EXTENSIONS.include?(extension)

  relative = source.delete_prefix("#{ROOT}/")
  target = File.join(PACKAGE_DIR, relative)
  FileUtils.mkdir_p(File.dirname(target))
  FileUtils.cp(source, target)
end
FileUtils.rm_f(rbz_path)

Dir.chdir(PACKAGE_DIR) do
  entries = Dir.children('.').sort
  expected = ['marine_plywood_nesting', 'marine_plywood_nesting.rb']
  abort("Unexpected package entries: #{entries.inspect}") unless entries == expected

  system('zip', '-qr', rbz_path, *expected) || abort('zip failed')
end

puts rbz_path
