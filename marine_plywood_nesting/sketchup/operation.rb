module MarinePlywoodNesting
  module Sketchup
    module Operation
      module_function

      def run(model, name)
        model.start_operation(name, true)
        result = yield
        model.commit_operation
        result
      rescue Exception
        model.abort_operation
        raise
      end
    end
  end
end
