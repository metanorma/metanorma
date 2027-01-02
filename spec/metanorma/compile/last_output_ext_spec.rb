# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Metanorma::Compile#last_output_ext?" do
  let(:compile) { Metanorma::Compile.new }

  it "treats the last extension in execution order as final" do
    compile.instance_variable_set(:@extensions, [:html, :presentation])
    expect(compile.send(:last_output_ext?, :html)).to be(true)
    expect(compile.send(:last_output_ext?, :presentation)).to be(false)
  end

  it "treats earlier extensions as non-final when another follows" do
    compile.instance_variable_set(:@extensions, [:html, :pdf, :presentation])
    expect(compile.send(:last_output_ext?, :html)).to be(false)
    expect(compile.send(:last_output_ext?, :pdf)).to be(true)
  end

  it "treats an extension as non-final when no extension list is recorded" do
    expect(compile.send(:last_output_ext?, :html)).to be(false)
  end
end
