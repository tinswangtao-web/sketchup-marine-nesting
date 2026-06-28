require_relative '../test_helper'

class PackageTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)

  def test_rbz_contains_only_runtime_allowlist_and_notices
    system('ruby', 'scripts/build_rbz.rb', chdir: ROOT, out: File::NULL) || flunk('build_rbz failed')
    entries = zip_entries(rbz_path)

    assert_includes entries, 'marine_plywood_nesting.rb'
    assert_includes entries, 'marine_plywood_nesting/THIRD_PARTY_NOTICES.md'
    assert_includes entries, 'marine_plywood_nesting/ui/index.html'
    assert entries.all? { |entry| entry == 'marine_plywood_nesting.rb' || entry.start_with?('marine_plywood_nesting/') }
    refute entries.any? { |entry| entry.start_with?('test/') || entry.include?('node_modules') || entry.end_with?('.map') }
  end

  def test_version_is_single_sourced_from_support_file
    loader = File.read(File.join(ROOT, 'marine_plywood_nesting.rb'))
    version = File.read(File.join(ROOT, 'marine_plywood_nesting/version.rb'))[/VERSION = '([^']+)'/, 1]

    assert_includes loader, "require_relative 'marine_plywood_nesting/version'"
    refute_includes loader, "EXTENSION.version = '0.1.0'"
    assert_includes loader, 'EXTENSION.version = VERSION'
    assert_equal '0.2.0', version
    assert_match(/\A\d+\.\d+\.\d+\z/, version)
  end

  def test_runtime_sources_are_utf8_and_offline
    runtime_files.each do |path|
      bytes = File.binread(path)
      assert bytes.force_encoding('UTF-8').valid_encoding?, "#{path} is not UTF-8"
      refute_match(%r{https?://}, bytes, "#{path} contains a runtime network URL")
    end
  end

  private

  def rbz_path
    version = File.read(File.join(ROOT, 'marine_plywood_nesting/version.rb'))[/VERSION = '([^']+)'/, 1]
    File.join(ROOT, 'dist', "marine_plywood_nesting-#{version}.rbz")
  end

  def zip_entries(path)
    IO.popen(['zipinfo', '-1', path], &:read).lines.map(&:strip)
  end

  def runtime_files
    Dir[File.join(ROOT, 'marine_plywood_nesting.rb')] +
      Dir[File.join(ROOT, 'marine_plywood_nesting/**/*')].select { |path| File.file?(path) }
  end
end
