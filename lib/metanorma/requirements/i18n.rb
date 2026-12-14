require "yaml"
require_relative "../../isodoc/i18n"

module IsoDoc
  class MnRequirementsI18n < I18n
    def load_yaml1(lang, script)
      tag = yaml_lang(lang, script)
      path = tag && File.join(__dir__, "i18n-yaml", "i18n-#{tag}.yaml")
      load_yaml2(path && File.file?(path) ? tag : "en")
    end

    def load_yaml2(str)
      YAML.load_file(File.join(__dir__, "i18n-yaml", "i18n-#{str}.yaml"))
    end
  end
end
