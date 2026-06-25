module MarinePlywoodNesting
  module Command
    class << self
      attr_reader :install_count

      def install
        return if @installed

        @installed = true
        @install_count = install_count.to_i + 1
        @controllers = {}
      end

      def controller_for(model)
        install unless @installed
        @controllers[model.object_id] ||= default_controller
      end

      def reset_for_test
        @installed = false
        @install_count = 0
        @controllers = {}
      end

      private

      def default_controller
        require_relative 'controller'
        null_analyzer = Object.new
        def null_analyzer.call(_selection, _config)
          Model::Job.new(id: 'empty', parts: [], issues: [])
        end
        null_bridge = Object.new
        def null_bridge.start(_job_id, _request); end
        def null_bridge.cancel; end
        null_previewer = Object.new
        def null_previewer.build(_job); end
        Controller.new(analyzer: null_analyzer, bridge: null_bridge, previewer: null_previewer)
      end
    end
  end
end
