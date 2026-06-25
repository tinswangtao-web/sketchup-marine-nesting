require_relative '../errors'
require_relative '../geometry/feature_extractor'
require_relative '../model/job'
require_relative 'leaf_collector'

module MarinePlywoodNesting
  module Sketchup
    class Analyzer
      def initialize(collector:, extractor: nil)
        @collector = collector
        @extractor = extractor || Geometry::FeatureExtractor.new(tolerance: 0.05)
      end

      def call(selection, config)
        parts = []
        issues = []

        collector.collect(selection).each do |leaf|
          begin
            payload = leaf.node.merge(
              'id' => leaf.id,
              'name' => leaf.name,
              'source' => {
                persistent_id_path: leaf.instance_path,
                world_transform: leaf.world_transform
              }
            )
            parts << extractor.extract(payload)
          rescue Geometry::FeatureExtractor::ExtractionError => e
            issues << Issue.new(
              severity: :blocking,
              code: e.code,
              part_id: leaf.id,
              name: leaf.name,
              instance_path: leaf.instance_path.split('/'),
              message: e.message,
              suggestion: suggestion_for(e.code)
            )
          end
        end

        Model::Job.new(id: "analysis-#{Time.now.to_i}", parts: issues.empty? ? parts : [], issues: issues)
      end

      private

      attr_reader :collector, :extractor

      def suggestion_for(code)
        case code
        when :double_sided_pocket
          '将双面加工拆分为后续独立流程，初版只支持 A 面加工。'
        when :unsupported_sloped_bottom, :unsupported_conical_bottom, :unsupported_curved_bottom
          '将槽底改为平行平面，或在首版中手工处理该加工。'
        else
          '检查该板件几何并修正后重试。'
        end
      end
    end
  end
end
