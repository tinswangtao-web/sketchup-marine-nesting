require 'sketchup.rb'
require 'extensions.rb'

module MarinePlywoodNesting
  EXTENSION = SketchupExtension.new('海洋板 CNC 排版', 'marine_plywood_nesting/main')
  EXTENSION.description = '展开、按厚度排版海洋板并导出 CNC DXF。'
  EXTENSION.version = '0.1.0'
  EXTENSION.creator = 'Tins'

  Sketchup.register_extension(EXTENSION, true)
end
