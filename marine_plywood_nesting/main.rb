require_relative 'version'
require_relative 'command'

unless file_loaded?(__FILE__)
  MarinePlywoodNesting::Command.install
  file_loaded(__FILE__)
end
