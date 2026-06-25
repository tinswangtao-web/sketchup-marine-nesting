module MarinePlywoodNesting
  class Issue
    VALID_SEVERITIES = [:blocking, :warning].freeze
    attr_reader :severity, :code, :part_id, :name, :instance_path, :message, :suggestion

    def initialize(severity:, code:, part_id:, name:, instance_path:, message:, suggestion:)
      raise ArgumentError, 'severity is invalid' unless VALID_SEVERITIES.include?(severity)
      raise ArgumentError, 'code is required' if code.nil? || code.to_s.empty?
      raise ArgumentError, 'message is required' if message.to_s.empty?

      @severity = severity
      @code = code
      @part_id = part_id
      @name = name
      @instance_path = Array(instance_path).map(&:freeze).freeze
      @message = message.freeze
      @suggestion = suggestion.to_s.freeze
      freeze
    end
  end
end
