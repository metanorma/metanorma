require_relative "../../spec_helper"

RSpec.describe Metanorma::Util do
  describe ".log" do
    after { Metanorma.configuration.logs = %i[warning error] }

    it "prints message for configured log types" do
      Metanorma.configuration.logs = %i[warning]
      expect { described_class.log("boom", :warning) }
        .to output("boom\n").to_stdout
    end

    # metanorma/core reaches metanorma-taste, canon and moxml, and this
    # Gemfile takes moxml from git: only Bundler puts it on the load path.
    # The bundle cannot be inherited from `bundle exec` here - CRuby runs
    # the command line's own -I/-r options before the RUBYOPT it exports,
    # and the RubyGems startup hook (BUNDLER_SETUP) that closes that gap
    # until Ruby 4.0 does not fire on 4.1 (#2031) - so the child sets the
    # bundle up itself, as its first require.
    it "aborts with the message on stderr when type is :fatal, " \
       "even unconfigured" do
      out = IO.popen(
        [Gem.ruby, "-rbundler/setup", "-Ilib", "-rmetanorma/core", "-e",
         "Metanorma.configuration.logs = []; " \
         "Metanorma::Util.log('boom', :fatal)"],
        err: [:child, :out], &:read
      )
      expect(out).to include("boom")
      expect($?).to have_attributes(exitstatus: 1)
    end
  end
end
