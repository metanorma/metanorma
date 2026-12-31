require "spec_helper"

# Index buckets are the term's first letter. A locale without a baked
# collation tailoring uses the root ordering, where an accent is a
# secondary difference on its base letter, so é and ê file under E
# (metanorma/metanorma-bipm#738). A tailored locale may give a letter
# its own place after z (sv å/ä/ö); those buckets stay apart (isodoc#975).
# The bare engine renders one flat list, so the bucket grouping shows in
# the entry order: entries of one bucket sort together by the locale's
# collation.
RSpec.describe "Index letter buckets under the locale collation" do
  def compile(language, terms)
    xml = <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata><language>#{language}</language><script>Latn</script></bibdata>
        <sections>
          <clause id="A">#{terms}</clause>
        </sections>
      </iso-standard>
    XML
    Metanorma::Presentation::XMLConvert.new(language: language, script: "Latn")
      .convert("index_buckets", xml, true)
  end

  def headwords(output)
    moxml_tree(output)
      .xpath("//*[local-name() = 'indexsect']/*[local-name() = 'ul']" \
             "/*[local-name() = 'li']")
      .map { |li| li.xpath("./text()").map(&:text).join[/\A[^,]+/].to_s.strip }
  end

  let(:latin_terms) do
    "<index><primary>Eman</primary></index>" \
      "<index><primary>être</primary></index>" \
      "<index><primary>élongé</primary></index>" \
      "<index><primary>zebra</primary></index>"
  end

  it "folds accented letters into their base letter in English" do
    expect(headwords(compile("en", latin_terms)))
      .to eq ["élongé", "Eman", "être", "zebra"]
  end

  it "folds accented letters into their base letter in French" do
    expect(headwords(compile("fr", latin_terms)))
      .to eq ["élongé", "Eman", "être", "zebra"]
  end

  it "keeps a tailored locale's letters in their own buckets" do
    terms = latin_terms +
      "<index><primary>ebra</primary></index>" \
      "<index><primary>år</primary></index>" \
      "<index><primary>äpple</primary></index>" \
      "<index><primary>öga</primary></index>"
    expect(headwords(compile("sv", terms)))
      .to eq ["ebra", "Eman", "élongé", "être", "zebra", "år", "äpple", "öga"]
  end
end
