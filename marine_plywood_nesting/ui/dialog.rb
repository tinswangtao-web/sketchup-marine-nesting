require_relative '../nesting/bridge'

module MarinePlywoodNesting
  module UI
    class Dialog
      def self.ui_path
        File.expand_path('index.html', __dir__)
      end

      def self.build(html_dialog, **callbacks)
        Nesting::Bridge.new({ dialog: html_dialog, ui_path: ui_path }.merge(callbacks))
      end
    end
  end
end
