require 'minitest/autorun'

module Sketchup
  @registered_extensions = []

  class << self
    attr_reader :registered_extensions

    def register_extension(extension, load_on_start)
      @registered_extensions << [extension, load_on_start]
    end
  end
end

class SketchupExtension
  attr_accessor :description, :version, :creator
  attr_reader :name, :loader

  def initialize(name, loader)
    @name = name
    @loader = loader
  end
end

$loaded_files = {}

def file_loaded?(path)
  $loaded_files.key?(path)
end

def file_loaded(path)
  $loaded_files[path] = true
end
