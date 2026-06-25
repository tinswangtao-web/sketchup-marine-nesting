module MarinePlywoodNesting
  module Nesting
    module Contract
      SCHEMA_VERSION = 1
      REQUEST_KEYS = [:schema_version, :job_id, :mode, :seed, :cancellation_token, :sheets, :spacing, :parts].freeze
      RESULT_KEYS = [:schema_version, :job_id, :placements, :sheets].freeze

      module_function

      def validate_request(request)
        hash = symbolize_keys(request)
        reject_unknown(hash, REQUEST_KEYS)
        raise ArgumentError, 'schema_version must be 1' unless hash[:schema_version] == SCHEMA_VERSION
        raise ArgumentError, 'mode must be fast or fine' unless [:fast, :fine, 'fast', 'fine'].include?(hash[:mode])
        finite!(hash[:spacing], 'spacing')

        seen = {}
        Array(hash[:parts]).each do |part|
          part_hash = symbolize_keys(part)
          id = part_hash.fetch(:id)
          raise ArgumentError, "duplicate part #{id}" if seen[id]

          seen[id] = true
          finite!(part_hash[:thickness], 'part thickness')
          validate_polygon(part_hash.fetch(:outer), "part #{id} outer")
        end

        Array(hash[:sheets]).each do |sheet|
          sheet_hash = symbolize_keys(sheet)
          [:thickness, :width, :height, :margin].each { |key| finite!(sheet_hash[key], "sheet #{key}") }
        end

        hash.freeze
      end

      def validate_result(request, result)
        request = validate_request(request)
        hash = symbolize_keys(result)
        reject_unknown(hash, RESULT_KEYS)
        raise ArgumentError, 'schema_version must be 1' unless hash[:schema_version] == SCHEMA_VERSION
        raise ArgumentError, 'job_id mismatch' unless hash[:job_id] == request[:job_id]

        expected = Array(request[:parts]).map { |part| symbolize_keys(part).fetch(:id) }.sort
        actual = Array(hash[:placements]).map { |placement| symbolize_keys(placement).fetch(:part_id) }.sort
        raise ArgumentError, 'placements must include every part exactly once' unless actual == expected

        hash
      end

      def symbolize_keys(hash)
        hash.each_with_object({}) { |(key, value), result| result[key.to_sym] = value }
      end

      def reject_unknown(hash, allowed)
        extra = hash.keys - allowed
        raise ArgumentError, "unknown field #{extra.first}" unless extra.empty?
      end

      def validate_polygon(points, label)
        raise ArgumentError, "#{label} must have at least three points" unless Array(points).length >= 3

        points.each do |point|
          raise ArgumentError, "#{label} point must have two coordinates" unless Array(point).length == 2

          finite!(point[0], "#{label} x")
          finite!(point[1], "#{label} y")
        end
      end

      def finite!(value, label)
        number = Float(value)
        raise ArgumentError, "#{label} must be finite" unless number.finite?

        number
      rescue TypeError
        raise ArgumentError, "#{label} must be numeric"
      end
    end
  end
end
