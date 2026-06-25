require 'rake/testtask'

Rake::TestTask.new(:test) do |t|
  t.pattern = 'test/{unit,integration}/**/*_test.rb'
end

task default: :test

task :verify do
  ruby 'scripts/verify.rb'
end

task :rbz do
  ruby 'scripts/build_rbz.rb'
end
