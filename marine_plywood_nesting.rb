require 'sketchup.rb'
require 'extensions.rb'
require_relative 'marine_plywood_nesting/version'

module MarinePlywoodNesting
  EXTENSION = SketchupExtension.new('展开板件预览', 'marine_plywood_nesting/main')
  EXTENSION.description = '识别并展开板件，生成 SketchUp 预览。'
  EXTENSION.version = VERSION
  EXTENSION.creator = 'Tins'

  Sketchup.register_extension(EXTENSION, true)
end
