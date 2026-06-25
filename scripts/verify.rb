require 'English'

def run(*command)
  puts command.join(' ')
  system(*command) || exit($CHILD_STATUS.exitstatus || 1)
end

run('ruby', '-Itest', '-e', "Dir['test/{unit,integration}/**/*_test.rb'].sort.each { |f| require File.expand_path(f) }")
run('npm', 'test')
run('npm', 'run', 'build')
run('ruby', 'scripts/build_rbz.rb')
