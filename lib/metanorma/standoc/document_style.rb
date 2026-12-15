# frozen_string_literal: true

require "yaml"

module Metanorma
  module Standoc
    # The DocumentStyle profile reader for the number renderer
    # (metanorma#1705). A DocumentStyle profile
    # (metanorma/standoc-models, document-style/) states how a document
    # reads; its `numbers` convention carries the decimal signs of the
    # number renderer's domain. This is the runtime reader: it loads a
    # profile, resolves the sign a document renders with, and the
    # resolved byte configures Plurimath's NumberFormatter (numbers stay
    # in plurimath; metanorma supplies configuration only).
    module DocumentStyle
      # The DecimalSign enum's total space, and the formatter `decimal`
      # byte each name configures Plurimath with.
      SIGNS = { "comma" => ",", "point" => "." }.freeze

      # A loud miss: a document named a sign the style does not admit,
      # or a profile named one outside the model's sign space. Never a
      # silent pick.
      class DecimalSignError < StandardError; end

      # A bound profile that does not exist, does not parse, or is not a
      # profile.
      class ProfileError < StandardError; end

      # One profile's `numbers` block: the decimal signs the style
      # admits, and which of them a document uses when it declares none.
      # Profiles without a numbers block (gb-2020, jis-2019) load empty:
      # no default, no admitted forms -- nothing is fed to the renderer,
      # and a document's choice is held to the model's sign space alone.
      class NumbersConvention
        attr_reader :default_sign

        def initialize(numbers_block, identifier: nil)
          @identifier = identifier
          choice = numbers_block.is_a?(Hash) && numbers_block["decimal_sign"]
          @default_sign, @admitted_forms = parse_convention(choice)
        end

        # The named-forms shape is standoc-models#79; the scalar shape
        # predates it: the named sign is both the default and the only
        # admitted form. No numbers block: no default, no admitted forms.
        def parse_convention(choice)
          case choice
          when Hash
            forms = admitted_from_forms(choice["forms"])
            [check_sign(choice["default"]), forms]
          when String, Symbol
            [check_sign(choice.to_s), [check_sign(choice.to_s)].freeze]
          else
            [nil, [].freeze]
          end
        end

        # The style states no convention of its own.
        def empty?
          default_sign.nil? && @admitted_forms.empty?
        end

        # Whether a document may choose +choice+: the profile's admitted
        # forms bind where it states them; otherwise the model's sign
        # space binds.
        def admitted?(choice)
          if @admitted_forms.empty?
            SIGNS.key?(choice)
          else
            @admitted_forms.include?(choice)
          end
        end

        # The sign in force: the document's own choice overrides the
        # style's default (the fourth provenance tier, as the punctuation
        # binding's document overrides do); the style default applies
        # when the document names none. A choice the style does not admit
        # is a loud miss naming the admitted forms, never a silent pick.
        def resolve(choice)
          return default_sign if choice.nil?

          admitted?(choice) or raise DecimalSignError,
                                     unadmitted_message(choice)
          choice
        end

        private

        def admitted_from_forms(forms)
          forms = {} unless forms.is_a?(Hash)
          forms.each_key do |name|
            next if SIGNS.key?(name)

            raise DecimalSignError, unadmitted_message(name)
          end
          forms.keys.freeze
        end

        def check_sign(name)
          return nil if name.nil?
          return name if SIGNS.key?(name)

          raise DecimalSignError, unadmitted_message(name)
        end

        def unadmitted_message(choice)
          # a check_sign miss during initialize precedes the ivar
          # assignment: the model's sign space names the remedy then
          if Array(@admitted_forms).empty?
            "unknown decimal sign #{choice.inspect}: the admitted signs " \
              "are #{SIGNS.keys.join(', ')}"
          else
            "unknown decimal sign #{choice.inspect}: the DocumentStyle " \
              "profile #{@identifier.inspect} admits " \
              "#{@admitted_forms.join(', ')}"
          end
        end
      end

      # One DocumentStyle profile instance (a document-style/*.yml file).
      class Profile
        attr_reader :identifier, :numbers

        def self.load(path)
          unless File.file?(path)
            raise ProfileError, "DocumentStyle profile not found: #{path}"
          end

          hash = YAML.load_file(path)
          hash.is_a?(Hash) or
            raise ProfileError, "not a DocumentStyle profile: #{path}"
          new(identifier: hash["identifier"], numbers: hash["numbers"])
        rescue Psych::SyntaxError => e
          raise ProfileError, "invalid DocumentStyle profile " \
                              "#{path}: #{e.message}"
        end

        # A profile-less document still resolves its :decimal-sign:
        # choice, against the model's sign space alone.
        def initialize(identifier: nil, numbers: nil)
          @identifier = identifier
          @numbers = NumbersConvention.new(numbers, identifier: identifier)
        end

        # The sign a document renders with: its :decimal-sign: choice
        # resolved against this profile's numbers convention; nil when
        # the document names none and the profile states no default.
        def decimal_sign(choice = nil)
          numbers.resolve(choice)
        end
      end
    end
  end
end
