require_relative "../../spec_helper"

RSpec.describe Metanorma::Registry do
  it "has a registry" do
    class NewProcessor < Metanorma::Processor
      def initialize
        @short = :new
      end

      def output_formats
        { xyz: "xyz" }
      end
    end
    registry = Metanorma::Registry.instance
    registry.register(NewProcessor)
    expect(registry.find_processor(:new)).to be_instance_of NewProcessor
    expect(registry.supported_backends).to include :new
    expect(registry.processors[:new]).to be_instance_of NewProcessor
    expect(registry.output_formats[:new]).to eq({ xyz: "xyz" })
  end

  it "deals with multiple aliases" do
    class NewProcessor < Metanorma::Processor
      def initialize
        @short = %i[new new2]
      end

      def output_formats
        { xyz: "xyz" }
      end
    end
    registry = Metanorma::Registry.instance
    registry.register(NewProcessor)
    expect(registry.find_processor(:new)).to be_instance_of NewProcessor
    expect(registry.find_processor(:new2)).to be_instance_of NewProcessor
    expect(registry.supported_backends).to include :new
    expect(registry.supported_backends).to include :new2
    expect(registry.processors[:new]).to be_instance_of NewProcessor
    expect(registry.processors[:new2]).to be_instance_of NewProcessor
    expect(registry.output_formats[:new]).to eq({ xyz: "xyz" })
    expect(registry.output_formats[:new2]).to eq({ xyz: "xyz" })
  end

  it "warns when registered class is not a Metanorma processor" do
    registry = Metanorma::Registry.instance
    expect { registry.register(Metanorma) }.to raise_error(Error)
  end

  it "resolves no legacy flavor names: each flavor has one name" do
    registry = Metanorma::Registry.instance
    %i[csd m3d mpfd csand].each do |legacy|
      expect(registry.alias(legacy)).to be_nil
    end
    expect(registry.alias(:unknown_flavor)).to be_nil
    expect(registry.alias(nil)).to be_nil
  end
end
