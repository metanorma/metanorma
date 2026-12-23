# frozen_string_literal: true

module Metanorma
  module Utils
    # Smart punctuation (curly quotes, dashes, ellipsis, (tm)/(c)/(r)) —
    # the rules metanorma has always applied via the sterile gem plus the
    # local overrides, as frozen constants (no gem, no per-instance state;
    # usable from any Ractor).
    module SmartFormat
      RULES = [
        [/(\S)'([^\'\p{Zs}])/, "\\1’\\2"],
        [/(\p{Zs})"(?!\s)/, "\\1“\\2"],
        [/"(\p{Zs})/, "”\\1"],
        [/'([\p{Zs}.])/, "’\\1"],
        ["'tain't", "’tain’t"],
        ["'twere", "’twere"],
        ["'twas", "’twas"],
        ["'tis", "’tis"],
        ["'twill", "’twill"],
        ["'Tain't", "’Tain’t"],
        [/\'(Tis|Twas|Twill|Twere)\b/, "’\\1"],
        ["'til", "’til"],
        ["'bout", "’bout"],
        ["'nuff", "’nuff"],
        ["'round", "’round"],
        ["'cause", "’cause"],
        ["'cos", "’cos"],
        ["i'm", "i’m"],
        [/\'n(?=[\p{Z}\s])/, "’n"],
        [/(?<!-)--(?!-(?!-))|(?<=--)--/, "—"],
        ["...", "…"],
        [/([—–])"(?![\p{Z}\s,;:!?)\]—–]|\.(?![\p{Z}\s]?\.)|\z)/, "\\1“"],
        [/([—–])\'(?![\p{Z}\s,;:!?)\]—–\d]|\.(?![\p{Z}\s]?\.)|\z)/, "\\1‘"],
        ["(tm)", "™"],
        ["(TM)", "™"],
        [/\([cC]\)(?=[\p{Z}\s]*\d)/, "©"],
        [/(copyright[\p{Z}\s]+)\([cC]\)/i, "\\1©"],
        [/(?<=[^\p{Z}\s(])\([rR]\)/, "®"],
        ["\"/\"", "”/“"],
        ["'/'", "’/‘"],
        [/([iI][nN]\s+)\'(\d\d\D)/, "\\1’\\2"],
        [/([iI][nN]\s+)\'(\d\d)$/, "\\1’\\2"],
        [/\'(\d\d)(?!’|\'|[^’\'\s]+[’\'][\p{P}\p{Z}])([\p{P}\p{Z}])/, "’\\1\\2"],
        [/s\'([^a-zA-Z0-9])/, "s’\\1"],
        [/"([:;])/, "”\\1"],
        [/\'s$/, "’s"],
        [/\'(\d\d(?:’|\')?s)/, "’\\1"],
        [/([\p{Z}\s]|&nbsp;|\A|"|\(|\[)\'/, "\\1‘"],
        [/(\S)\'([^\'\s])/, "\\1’\\2"],
        [/([\p{Z}\s]|&nbsp;|\A|\(|\[)"(?![\p{Z}\s]|&nbsp;)/, "\\1“"],
        [/"(\s|\S|\Z)/, "”\\1"],
        [/\'([\s.]|\Z)/, "’\\1"],
        [/(\b[1-9]\d*|0)x([1-9]\d*|0\b)/, "\\1×\\2"],
        [/([a-z])'(t|d|s|ll|re|ve)(\b)/i, "\\1’\\2\\3"],
      ].freeze

      module_function

      def format(string)
        out = string.to_s
        out = out.dup if out.frozen?
        RULES.each { |pattern, replacement| out.gsub!(pattern, replacement) }
        out
      end
    end
  end
end
