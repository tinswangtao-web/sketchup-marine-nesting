require 'English'
require 'set'

def run(*command)
  puts command.join(' ')
  system(*command) || exit($CHILD_STATUS.exitstatus || 1)
end

def git_status_paths
  output = `git status --porcelain`
  output.lines.map { |line| line[3..].strip }.to_set
end

def allowed_generated_path?(path)
  path.start_with?('dist/') || path.start_with?('marine_plywood_nesting/ui/nesting/vendor/')
end

def verify_generated_file_allowlist(before)
  after = git_status_paths
  generated = after - before
  unexpected = generated.reject { |path| allowed_generated_path?(path) }
  return if unexpected.empty?

  warn "Generated files outside allowlist: #{unexpected.to_a.sort.join(', ')}"
  exit 1
end

before_build = git_status_paths
run('ruby', '-Itest', '-e', "Dir['test/{unit,integration}/**/*_test.rb'].sort.each { |f| require File.expand_path(f) }")
run('npm', 'test')
run('npm', 'run', 'build')
run('ruby', 'scripts/build_rbz.rb')
verify_generated_file_allowlist(before_build)
