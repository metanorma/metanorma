# frozen_string_literal: true

require "spec_helper"
require "open3"
require "tempfile"

# FontistHelper and FontWeights are registered when lib/metanorma/util.rb
# loads. metanorma/core defines Metanorma::Util without them, so a
# registration that depends on an autoload declared before the module exists
# is lost on every path that reaches the core first (the NameError of
# 2.5.34). Each path loads in its own process, because the order is global.
RSpec.describe "Util member registration" do
  # What the paths are compared on is the child's exit status and the value
  # it prints. stderr is not part of that: a required library may report the
  # install it is running on there - leptris writes "native acceleration
  # unavailable" when its compiled read layer is missing for the running
  # Ruby - and that leaves the reported value intact.
  #
  # The child sets the bundle up itself: the paths below reach metanorma-taste
  # and the git-sourced moxml behind it, and the bundle cannot be inherited
  # from `bundle exec` on every Ruby (#2031).
  def fontist_helper_name_through(*requires, rubyopt: nil)
    program = "#{requires.map { |r| "require #{r.inspect}" }.join("; ")}; " \
              "print Metanorma::Util::FontistHelper.name"
    stdout, _, status = Open3.capture3({ "RUBYOPT" => rubyopt }.compact,
                                       Gem.ruby, "-rbundler/setup", "-e", program)
    [status.success?, stdout]
  end

  it "follows the compile legs when the entry file is not loaded" do
    expect(fontist_helper_name_through("metanorma/compile/compile"))
      .to eq([true, "Metanorma::Util::FontistHelper"])
  end

  it "follows the collection renderer when the entry file is not loaded" do
    expect(fontist_helper_name_through("metanorma/collection/renderer/renderer"))
      .to eq([true, "Metanorma::Util::FontistHelper"])
  end

  it "follows the entry file when metanorma/core loaded first" do
    expect(fontist_helper_name_through("metanorma/core", "metanorma"))
      .to eq([true, "Metanorma::Util::FontistHelper"])
  end

  it "is unaffected by a library reporting on stderr as it loads" do
    # The Ruby 4.1 install of leptris 1.10.11.0 warns on stderr at require
    # time; preload a stub that does the same, so the comparison is proven
    # to read stdout only.
    stub = Tempfile.new(["loaded_library_warning", ".rb"])
    stub.write(%(warn "leptris: native acceleration unavailable (stub); " \
                     "using the FFI surface\n"))
    stub.close
    expect(fontist_helper_name_through("metanorma/core", "metanorma",
                                       rubyopt: "-r#{stub.path}"))
      .to eq([true, "Metanorma::Util::FontistHelper"])
  end
end
