module MarinePlywoodNesting
  class Config
    DICTIONARY = 'marine_plywood_nesting'.freeze
    DEFAULTS = {
      sheet_width: 1220.0,
      sheet_height: 2440.0,
      edge_margin: 2.0,
      part_spacing: 6.0,
      thickness_presets: [6, 9, 12, 15, 18, 21, 24],
      thickness_tolerance: 0.2,
      modelling_tolerance: 0.05,
      cutter_diameter: 6.0
    }.freeze

    ATTRIBUTES = DEFAULTS.keys.freeze

    attr_reader(*ATTRIBUTES)

    def self.default
      new(**DEFAULTS)
    end

    def self.load(store)
      stored = symbolize_keys(store.read(DICTIONARY) || {})
      new(**DEFAULTS.merge(stored))
    end

    def self.symbolize_keys(hash)
      hash.each_with_object({}) { |(key, value), result| result[key.to_sym] = value }
    end

    def initialize(**attributes)
      values = DEFAULTS.merge(attributes)
      @sheet_width = positive_float(values[:sheet_width], :sheet_width)
      @sheet_height = positive_float(values[:sheet_height], :sheet_height)
      @edge_margin = non_negative_float(values[:edge_margin], :edge_margin)
      @part_spacing = non_negative_float(values[:part_spacing], :part_spacing)
      @thickness_presets = normalize_presets(values[:thickness_presets])
      @thickness_tolerance = positive_float(values[:thickness_tolerance], :thickness_tolerance)
      @modelling_tolerance = positive_float(values[:modelling_tolerance], :modelling_tolerance)
      @cutter_diameter = positive_float(values[:cutter_diameter], :cutter_diameter)
      freeze
    end

    def with(**overrides)
      self.class.new(**to_h.merge(overrides))
    end

    def save(store)
      store.write(DICTIONARY, to_h)
    end

    def to_h
      ATTRIBUTES.each_with_object({}) do |attribute, result|
        value = public_send(attribute)
        result[attribute] = value.is_a?(Array) ? value.dup : value
      end
    end

    private

    def positive_float(value, name)
      number = Float(value)
      raise ArgumentError, "#{name} must be positive" unless number.positive?

      number
    rescue TypeError
      raise ArgumentError, "#{name} must be numeric"
    end

    def non_negative_float(value, name)
      number = Float(value)
      raise ArgumentError, "#{name} must be non-negative" if number.negative?

      number
    rescue TypeError
      raise ArgumentError, "#{name} must be numeric"
    end

    def normalize_presets(values)
      presets = Array(values).map { |value| positive_float(value, :thickness_presets) }
      raise ArgumentError, 'thickness_presets cannot be empty' if presets.empty?
      raise ArgumentError, 'thickness_presets must be unique' unless presets.uniq.length == presets.length

      presets.sort.freeze
    end
  end
end
