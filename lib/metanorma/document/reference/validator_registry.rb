# frozen_string_literal: true

module Metanorma
  module Document
    module Reference
      # Validator lookup by media type or file extension. Validators are
      # stateless objects answering #media_types, #extensions and
      # #validate(path, **options) -> ValidationResult. External plugins
      # register a validator for the media types/extensions they handle
      # without editing the caller.
      class ValidatorRegistry
        def initialize
          @by_media_type = {}
          @by_extension = {}
        end

        def register(validator)
          Array(validator.media_types).each do |type|
            @by_media_type[normalize_media_type(type)] = validator
          end
          Array(validator.extensions).each do |ext|
            @by_extension[normalize_extension(ext)] = validator
          end
          self
        end

        # The validator for +media_type+ (with parameters stripped) or the
        # extension of +path+, in that order.
        def validator_for(path: nil, media_type: nil)
          type = normalize_media_type(media_type)
          return @by_media_type[type] if !type.empty? && @by_media_type.key?(type)

          ext = normalize_extension(File.extname(path.to_s))
          @by_extension[ext]
        end

        def for_media_type(media_type)
          @by_media_type[normalize_media_type(media_type)]
        end

        def for_extension(extension)
          @by_extension[normalize_extension(extension)]
        end

        def validators
          (@by_media_type.values + @by_extension.values).uniq
        end

        private

        def normalize_media_type(type)
          type.to_s.split(";", 2).first.to_s.strip.downcase
        end

        def normalize_extension(ext)
          ext.to_s.downcase.delete_prefix(".")
        end
      end
    end
  end
end
