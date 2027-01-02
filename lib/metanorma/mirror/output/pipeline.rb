# frozen_string_literal: true

module Metanorma
  module Mirror
    module Output
      class Pipeline
        attr_reader :steps, :context

        def initialize(xml_path: nil, document: nil, steps: nil, flavor: nil,
                       title: nil, id_strategy: nil)
          @steps = steps || [Steps::ParseXml, Steps::TransformMirror, Steps::AttachMetadata]
          @context = PipelineContext.new(
            xml_path: xml_path,
            document: document,
            flavor: flavor,
            title: title || (xml_path && File.basename(xml_path, ".*")),
            id_strategy: id_strategy,
          )
        end

        def process
          @steps.each { |step_class| step_class.new.call(@context) }
          Model::Guide.new(
            content: @context.content,
            meta: @context.meta,
            title: @context.title,
            document: @context.parsed,
          )
        end

        module Steps
          class ParseXml
            def call(context)
              return unless context.parsed.nil?

              flavor = context.flavor || infer_flavor(context.xml_path)
              doc_class = flavor_class(flavor)
              xml_content = File.read(context.xml_path)
              context.parsed = doc_class.from_xml(xml_content)
            end

            def self.flavor_map
              @flavor_map ||= Metanorma.constants.each_with_object({}) do |c, map|
                next unless c.to_s.end_with?("Document")

                flavor = c.to_s.delete_suffix("Document").downcase
                map[flavor] = c.to_s
              end.freeze
            end

            def infer_flavor(xml_path)
              basename = File.basename(xml_path, ".*")
              from_name = basename.split("-").first.to_s.downcase
              return from_name if self.class.flavor_map.key?(from_name)

              File.dirname(xml_path).split("/").reverse_each do |seg|
                prefix = seg.split("-").first.to_s.downcase
                return prefix if self.class.flavor_map.key?(prefix)
              end

              nil
            end

            def flavor_class(flavor)
              camel = flavor.split("_").map(&:capitalize).join
              new_namespace = "Metanorma::#{camel}::Document"
              begin
                require "metanorma/#{flavor}/document"
              rescue LoadError
                nil
              end
              if Object.const_defined?(new_namespace)
                root = Object.const_get(new_namespace).const_get(:Root)
                # Abstract bases (e.g. Standoc::Document::Root) declare no
                # root element — they are type-only and cannot parse a
                # document. Fall through to the concrete standard root.
                mappings = root.respond_to?(:mappings_for) ? root.mappings_for(:xml) : nil
                return root if mappings && mappings.root_element
              end

              begin
                require_relative "../../standoc"
              rescue LoadError
                nil
              end
              class_name = self.class.flavor_map[flavor] || "StandardDocument"
              klass = Metanorma.const_get(class_name)
              mappings = klass.const_get(:Root).respond_to?(:mappings_for) ? klass.const_get(:Root).mappings_for(:xml) : nil
              # Legacy aliases may point back at the same abstract base.
              return klass.const_get(:Root) if mappings && mappings.root_element

              Metanorma::StandardDocument.const_get(:Root)
            end
          end

          class TransformMirror
            def call(context)
              id_strategy = context.id_strategy || Mirror::DEFAULT_ID_STRATEGY
              transformer = Mirror::Transformer.new(id_strategy: id_strategy)
              context.content = transformer.from_metanorma(context.parsed)
            end
          end

          class AttachMetadata
            def call(context)
              parsed = context.parsed
              return unless parsed

              bibdata = SafeAttr.read(parsed, :bibdata)
              return unless bibdata

              meta = {}
              meta["title"] = Metadata.title_from_bibdata(bibdata)
              meta["flavor"] = context.flavor if context.flavor
              context.meta = meta
            end
          end
        end
      end
    end
  end
end
