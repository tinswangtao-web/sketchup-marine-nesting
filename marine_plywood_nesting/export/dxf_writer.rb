module MarinePlywoodNesting
  module Export
    DxfWarning = Struct.new(:code, :message, keyword_init: true)
    DxfResult = Struct.new(:bytes, :warnings, keyword_init: true)

    class DxfWriter
      def write(manifest)
        @warnings = []
        lines = []
        header(lines)
        tables(lines, manifest.fetch(:layers))
        entities(lines, manifest)
        lines << '0' << 'EOF'
        bytes = lines.join("\n").b
        DxfResult.new(bytes: bytes, warnings: @warnings)
      end

      private

      def header(lines)
        lines.concat ['0', 'SECTION', '2', 'HEADER']
        lines.concat ['9', '$ACADVER', '  1', 'AC1009']
        lines.concat ['9', '$DWGCODEPAGE', '  3', 'ANSI_936']
        lines.concat ['0', 'ENDSEC']
      end

      def tables(lines, layers)
        lines.concat ['0', 'SECTION', '2', 'TABLES', '0', 'TABLE', '2', 'LAYER']
        layers.each do |layer|
          lines.concat ['0', 'LAYER', '2', sanitize_layer(layer), '70', '0', '62', '7', '6', 'CONTINUOUS']
        end
        lines.concat ['0', 'ENDTAB', '0', 'ENDSEC']
      end

      def entities(lines, manifest)
        lines.concat ['0', 'SECTION', '2', 'ENTITIES']
        manifest.fetch(:polylines, []).each { |polyline| polyline(lines, polyline) }
        manifest.fetch(:circles, []).each { |circle| circle(lines, circle) }
        manifest.fetch(:labels, []).each { |label| text(lines, label) }
        lines.concat ['0', 'ENDSEC']
      end

      def polyline(lines, polyline)
        lines.concat ['0', 'POLYLINE', '8', sanitize_layer(polyline.fetch(:layer)), '66', '1', '70', polyline.fetch(:closed, true) ? '1' : '0']
        polyline.fetch(:points).each do |point|
          lines.concat ['0', 'VERTEX', '8', sanitize_layer(polyline.fetch(:layer)), '10', float(point[0]), '20', float(point[1]), '30', '0']
          lines.concat ['42', float(point[2])] if point.length > 2 && point[2].to_f != 0.0
        end
        lines.concat ['0', 'SEQEND']
      end

      def circle(lines, circle)
        centre = circle.fetch(:centre)
        lines.concat ['0', 'CIRCLE', '8', sanitize_layer(circle.fetch(:layer)), '10', float(centre[0]), '20', float(centre[1]), '30', '0', '40', float(circle.fetch(:radius))]
      end

      def text(lines, label)
        encoded = encode_text(label.fetch(:text))
        lines.concat ['0', 'TEXT', '8', sanitize_layer(label.fetch(:layer)), '10', float(label.fetch(:x)), '20', float(label.fetch(:y)), '30', '0', '40', '5', '1', encoded]
      end

      def encode_text(text)
        source = text.to_s
        encoded = source.encode('GBK', invalid: :replace, undef: :replace, replace: '')
        roundtrip = encoded.encode('UTF-8', invalid: :replace, undef: :replace, replace: '')
        return encoded if roundtrip == source

        @warnings << DxfWarning.new(code: 'gbk_fallback', message: 'Text could not be represented in GBK')
        stable = source[/\AP\d+/] || source.encode('GBK', invalid: :replace, undef: :replace, replace: '')
        stable.encode('GBK', invalid: :replace, undef: :replace, replace: '')
      end

      def sanitize_layer(layer)
        layer.to_s.upcase.gsub(/[^A-Z0-9_]/, '_')
      end

      def float(value)
        number = Float(value)
        number = 0.0 if number.abs < 0.0000005
        format('%.6f', number).sub(/\.?0+\z/, '')
      end
    end
  end
end
