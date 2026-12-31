require "yaml"
require_relative "../i18n"

module Metanorma
  class Requirements
    # mn-requirements' label vocabulary, layered over the shared i18n
    # engine: the requirement label packs live beside this file
    # (i18n-yaml/), keyed by the same language tags.
    class I18n < ::Metanorma::I18n
      def load_yaml1(lang, script)
        tag = yaml_lang(lang, script)
        path = tag && File.join(__dir__, "i18n-yaml", "i18n-#{tag}.yaml")
        load_yaml2(path && File.file?(path) ? tag : "en")
      end

      def load_yaml2(str)
        YAML.load_file(File.join(__dir__, "i18n-yaml", "i18n-#{str}.yaml"))
      end

      def self.publish_ractor_state!
        Metanorma::Core::RactorPublication.publish_constants!(self,
                                                              tolerant: true)
      end
    end
  end
end
