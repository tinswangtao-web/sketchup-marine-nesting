module MarinePlywoodNesting
  module Command
    class << self
      attr_reader :install_count

      def install
        @install_count = install_count.to_i + 1
      end
    end
  end
end
