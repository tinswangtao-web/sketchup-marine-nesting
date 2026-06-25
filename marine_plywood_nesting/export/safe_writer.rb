require_relative 'dxf_writer'
require_relative 'validator'

module MarinePlywoodNesting
  module Export
    class SafeWriter
      def initialize(writer: DxfWriter.new, validator: Validator.new)
        @writer = writer
        @validator = validator
      end

      def write(path, manifest)
        dir = File.dirname(path)
        tmp = File.join(dir, ".#{File.basename(path)}.tmp.#{$$}")
        result = @writer.write(manifest)
        File.open(tmp, 'wb') do |file|
          file.write(result.bytes)
          file.flush
          file.fsync
        end
        @validator.validate(File.binread(tmp))
        File.rename(tmp, path)
        result
      ensure
        File.delete(tmp) if tmp && File.exist?(tmp)
      end
    end
  end
end
