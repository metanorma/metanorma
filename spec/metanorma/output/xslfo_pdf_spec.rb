require "spec_helper"

RSpec.describe Metanorma::Output::XslfoPdf do
  around do |example|
    context = Metanorma::Context.current
    saved = context.pdf_service
    example.run
  ensure
    context.pdf_service = saved
  end

  it "calls Mn2pdf directly without a pdf service" do
    Metanorma::Context.current.pdf_service = nil
    allow(Mn2pdf).to receive(:convert)
    described_class.new.convert("doc.xml", "doc.pdf", "doc.xsl", { a: 1 })
    expect(Mn2pdf).to have_received(:convert)
      .with("doc.xml", "doc.pdf", "doc.xsl", { a: 1 })
  end

  context "with a bound pdf service port" do
    before do
      skip "Ractor::Port requires Ruby 4.0+" unless defined?(Ractor::Port)
    end

    it "delegates to the pdf service port and waits for the reply" do
      requests = Ractor::Port.new
      Metanorma::Context.current.pdf_service = requests
      allow(Mn2pdf).to receive(:convert)
      job = nil
      server = Thread.new do
        job = requests.receive
        job.reply.send([:ok])
      end
      described_class.new.convert("doc.xml", "doc.pdf", "doc.xsl", { a: 1 })
      server.join
      expect(job).to be_a(described_class::Job)
      expect(job.label).to eq("doc.pdf")
      expect(job.url_path).to eq("doc.xml")
      expect(job.output_path).to eq("doc.pdf")
      expect(job.xsl_stylesheet).to eq("doc.xsl")
      expect(job.options).to eq({ a: 1 })
      expect(Mn2pdf).not_to have_received(:convert)
    end

    it "raises when the pdf service reports a failure" do
      requests = Ractor::Port.new
      Metanorma::Context.current.pdf_service = requests
      server = Thread.new do
        job = requests.receive
        job.reply.send([:error, "mn2pdf failed! boom"])
      end
      expect do
        described_class.new.convert("doc.xml", "doc.pdf", "doc.xsl", {})
      end.to raise_error(/PDF rendering failed: mn2pdf failed! boom/)
      server.join
    end
  end

  it "does nothing with a nil url, output or stylesheet" do
    allow(Mn2pdf).to receive(:convert)
    described_class.new.convert(nil, "doc.pdf", "doc.xsl", {})
    described_class.new.convert("doc.xml", nil, "doc.xsl", {})
    described_class.new.convert("doc.xml", "doc.pdf", nil, {})
    expect(Mn2pdf).not_to have_received(:convert)
  end
end
