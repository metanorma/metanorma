module Metanorma
  module Standoc
    class Cleanup
      def relaton_iev_cleanup(xmldoc)
        _, err = RelatonIev::iev_cleanup(xmldoc, @bibdb)
        err.each do |e|
          @log.add("RELATON_5", nil, params: e)
        end
      end

      RELATON_SEVERITIES =
        { "INFO": "RELATON_4", "WARN":  "RELATON_3", "ERROR":  "RELATON_2",
          "FATAL": "RELATON_1", "UNKNOWN":  "RELATON_4" }.freeze

      def relaton_log_cleanup(_xmldoc)
        @relaton_log or return
        @relaton_log.rewind
        @relaton_log.string.split(/(?<=})\n(?={)/).each do |l|
          e = relaton_log_entry(l) or next
          relaton_log_add?(e) and
            @log.add(RELATON_SEVERITIES[e["severity"].to_sym], e["key"],
                     params: [e["message"]])
        end
      end

      # A line the logger wrote in a shape that cannot be read back is
      # reported verbatim: a log entry never ends the compile.
      def relaton_log_entry(line)
        JSON.parse(line)
      rescue JSON::ParserError
        @log.add("RELATON_4", nil, params: [line.strip])
        nil
      end

      def relaton_log_add?(entry)
        entry["message"].include?("Fetching from") and return false
        entry["message"].include?("Downloaded index from") and return false
        entry["message"].start_with?("Found:") or return true
        id = /^Found: `(.+)`$/.match(entry["message"]) or return true
        !relaton_key_eqv?(entry["key"], id[1])
      end

      def relaton_key_eqv?(sought, found)
        sought = sought.sub(" (all parts)", "").sub(/:(19|20)\d\d$/, "")
        found = found.sub(" (all parts)", "").sub(/:(19|20)\d\d$/, "")
        sought.end_with?(found)
      end
    end
  end
end
