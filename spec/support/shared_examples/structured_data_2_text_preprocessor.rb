RSpec.shared_examples "structured data 2 text preprocessor" do
  before do
    unless defined?(Metanorma::Plugin::Lutaml::Data2TextPreprocessor)
      skip "metanorma-plugin-lutaml is not in this bundle: *2text macros are consumer-declared"
    end
  end

  describe "#process" do
    let(:example_file) { "example.#{extension}" }

    before do
      File.open(example_file, "w") do |n|
        n.puts(transform_to_type(example_content))
      end
    end

    after do
      FileUtils.rm_rf(example_file)
    end

    context "Array of hashes" do
      let(:example_content) do
        [{ "name" => "spaghetti",
           "desc" => "wheat noodles of 9mm diameter",
           "symbol" => "SPAG",
           "symbol_def" =>
           "the situation is message like spaghetti at a kid's meal" }]
      end
      let(:input) do
        <<~TEXT
          = Document title
          Author
          :docfile: test.adoc
          :nodoc:
          :novalid:
          :no-isobib:
          :imagesdir: spec/assets

          [#{extension}2text,#{example_file},my_context]
          ----
          {my_context.*,item,EOF}
            {item.name}:: {item.desc}
          {EOF}
          ----
        TEXT
      end
      let(:output) do
        <<~TEXT
          #{BLANK_HDR}
          <sections>
          <dl id='_'>
            <dt>spaghetti</dt>
            <dd id="_">
              <p id='_'>wheat noodles of 9mm diameter</p>
            </dd>
          </dl>
          </sections>
          </metanorma>
        TEXT
      end

      it "correctly renders input" do
        expect(strip_guid(Asciidoctor
          .convert(input, backend: :standoc, header_footer: true)))
          .to be_xml_equivalent_to output
      end
    end

    context "An array of strings" do
      let(:example_content) do
        ["lorem", "ipsum", "dolor"]
      end
      let(:input) do
        <<~TEXT
          = Document title
          Author
          :docfile: test.adoc
          :nodoc:
          :novalid:
          :no-isobib:
          :imagesdir: spec/assets

          [#{extension}2text,#{example_file},ar]
          ----
          {ar.*,s,EOS}
          === {s.#} {s}

          This section is about {s}.

          {EOS}
          ----
        TEXT
      end
      let(:output) do
        <<~TEXT
          #{BLANK_HDR}
          <sections>
          <clause id="_" inline-header="false" obligation="normative">
             <title id="_">0 lorem</title>
             <p id='_'>This section is about lorem.</p>
           </clause>
           <clause id="_" inline-header='false' obligation='normative'>
             <title id="_">1 ipsum</title>
             <p id='_'>This section is about ipsum.</p>
           </clause>
           <clause id="_" inline-header='false' obligation='normative'>
             <title id="_">2 dolor</title>
             <p id='_'>This section is about dolor.</p>
            </clause>
          </sections>
          </metanorma>
        TEXT
      end

      it "correctly renders input" do
        expect(strip_guid(Asciidoctor
          .convert(input, backend: :standoc, header_footer: true)))
          .to be_xml_equivalent_to output
      end
    end

    context "A simple hash" do
      let(:example_content) do
        { "name" => "Lorem ipsum", "desc" => "dolor sit amet" }
      end
      let(:input) do
        <<~TEXT
          = Document title
          Author
          :docfile: test.adoc
          :nodoc:
          :novalid:
          :no-isobib:
          :imagesdir: spec/assets

          [#{extension}2text,#{example_file},my_item]
          ----
          === {my_item.name}

          {my_item.desc}
          ----
        TEXT
      end
      let(:output) do
        <<~TEXT
          #{BLANK_HDR}
          <sections>
          <clause id="_" inline-header="false" obligation="normative">
            <title id="_">Lorem ipsum</title>
            <p id='_'>dolor sit amet</p>
          </clause>
          </sections>
          </metanorma>
        TEXT
      end

      it "correctly renders input" do
        expect(strip_guid(Asciidoctor
          .convert(input, backend: :standoc, header_footer: true)))
          .to be_xml_equivalent_to output
      end
    end

    context "A simple hash with free keys" do
      let(:example_content) do
        { "name" => "Lorem ipsum", "desc" => "dolor sit amet" }
      end
      let(:input) do
        <<~TEXT
          = Document title
          Author
          :docfile: test.adoc
          :nodoc:
          :novalid:
          :no-isobib:
          :imagesdir: spec/assets

          [#{extension}2text,#{example_file},my_item]
          ----
          {my_item.*,key,EOI}
          === {key}

          {my_item[key]}

          {EOI}
          ----
        TEXT
      end
      let(:output) do
        <<~TEXT
          #{BLANK_HDR}
          <sections>
          <clause id="_" inline-header="false" obligation="normative">
              <title id="_">name</title>
              <p id='_'>Lorem ipsum</p>
            </clause>
            <clause id="_" inline-header='false' obligation='normative'>
              <title id="_">desc</title>
              <p id='_'>dolor sit amet</p>
          </clause>
          </sections>
          </metanorma>
        TEXT
      end

      it "correctly renders input" do
        expect(strip_guid(Asciidoctor
          .convert(input, backend: :standoc, header_footer: true)))
          .to be_xml_equivalent_to output
      end
    end

    context "An array of hashes" do
      let(:example_content) do
        [{ "name" => "Lorem", "desc" => "ipsum", "nums" => [2] },
         { "name" => "dolor", "desc" => "sit", "nums" => [] },
         { "name" => "amet", "desc" => "lorem", "nums" => [2, 4, 6] }]
      end
      let(:input) do
        <<~TEXT
          = Document title
          Author
          :docfile: test.adoc
          :nodoc:
          :novalid:
          :no-isobib:
          :imagesdir: spec/assets

          [#{extension}2text,#{example_file},ar]
          ----
          {ar.*,item,EOF}

          {item.name}:: {item.desc}

          {item.nums.*,num,EON}
          - {item.name}: {num}
          {EON}

          {EOF}
          ----
        TEXT
      end
      let(:output) do
        <<~TEXT
            #{BLANK_HDR}
            <sections>
            <dl id='_'>
            <dt>Lorem</dt>
            <dd id="_">
              <p id='_'>ipsum</p>
              <ul id='_'>
                <li>
                  <p id='_'>Lorem: 2</p>
                </li>
              </ul>
            </dd>
            <dt>dolor</dt>
            <dd id="_">
              <p id='_'>sit</p>
            </dd>
            <dt>amet</dt>
            <dd id="_">
              <p id='_'>lorem</p>
              <ul id='_'>
                <li>
                  <p id='_'>amet: 2</p>
                </li>
                <li>
                  <p id='_'>amet: 4</p>
                </li>
                <li>
                  <p id='_'>amet: 6</p>
                </li>
              </ul>
            </dd>
          </dl>
            </sections>
            </metanorma>
        TEXT
      end

      it "correctly renders input" do
        expect(strip_guid(Asciidoctor
          .convert(input, backend: :standoc, header_footer: true)))
          .to be_xml_equivalent_to output
      end
    end

    context "An array with interpolated file names, etc. \
              for Asciidoc's consumption" do
      let(:example_content) do
        { "prefix" => "doc-", "items" => ["lorem", "ipsum", "dolor"] }
      end
      let(:input) do
        <<~TEXT
          = Document title
          Author
          :docfile: test.adoc
          :nodoc:
          :novalid:
          :no-isobib:
          :imagesdir: spec/assets

          [#{extension}2text,#{example_file},#{extension}]
          ------
          First item is {#{extension}.items[0]}.
          Last item is {#{extension}.items[-1]}.

          {#{extension}.items.*,s,EOS}
          === {s.#} -> {s.# + 1} {s} == {#{extension}.items[s.#]}

          [source,ruby]
          ----
          include::{#{extension}.prefix}{s.#}.rb[]
          ----

          {EOS}
          ------
        TEXT
      end
      let(:output) do
        <<~TEXT
          #{BLANK_HDR}
            <preface>
              <foreword id='_' obligation='informative'>
                <title id="_">Foreword</title>
                <p id='_'>First item is lorem. Last item is dolor.</p>
              </foreword>
            </preface>
            <sections>
              <clause id="_" inline-header='false' obligation='normative'>
                <title id="_">0 → 1 lorem == lorem</title>
                <sourcecode lang='ruby' id='_'><body>link:doc-0.rb[role=include]</body></sourcecode>
              </clause>
              <clause id="_" inline-header='false' obligation='normative'>
                <title id="_">1 → 2 ipsum == ipsum</title>
                <sourcecode lang='ruby' id='_'><body>link:doc-1.rb[role=include]</body></sourcecode>
              </clause>
              <clause id="_" inline-header='false' obligation='normative'>
                <title id="_">2 → 3 dolor == dolor</title>
                <sourcecode lang='ruby' id='_'><body>link:doc-2.rb[role=include]</body></sourcecode>
              </clause>
            </sections>
          </metanorma>
        TEXT
      end

      it "correctly renders input" do
        expect(strip_guid(Asciidoctor
          .convert(input, backend: :standoc, header_footer: true)))
          .to be_xml_equivalent_to output
      end
    end

    context "Array of language codes" do
      let(:example_content) do
        YAML.safe_load(
          File.read(File.expand_path("../../assets/codes.yml", __dir__)),
        )
      end
      let(:input) do
        <<~TEXT
          = Document title
          Author
          :docfile: test.adoc
          :nodoc:
          :novalid:
          :no-isobib:
          :imagesdir: spec/assets

          [#{extension}2text,#{example_file},ar]
          ----
          {ar.*,item,EOF}
          .{item.values[1]}
          [%noheader,cols="h,1"]
          |===
          {item.*,key,EOK}
          | {key} | {item[key]}

          {EOK}
          |===
          {EOF}
          ----
        TEXT
      end
      let(:output) do
        <<~TEXT
          #{BLANK_HDR}
            <sections>
              #{File.read(File.expand_path('../../examples/codes_table.html', __dir__))}
            </sections>
          </metanorma>
        TEXT
      end

      it "correctly renders input" do
        expect(strip_guid(Asciidoctor
          .convert(input, backend: :standoc, header_footer: true)))
          .to be_xml_equivalent_to output
      end
    end

    context "Nested hash dot notation" do
      let(:example_content) do
        { "data" =>
          { "acadsin-zho-hani-latn-2002" =>
            { "code" => "acadsin-zho-hani-latn-2002",
              "name" => {
                "en" => "Academica Sinica -- Chinese Tongyong Pinyin (2002)",
              },
              "authority" => "acadsin",
              "lang" => { "system" => "iso-639-2", "code" => "zho" },
              "source_script" => "Hani",
              "target_script" => "Latn",
              "system" =>
              { "id" => "2002",
                "specification" =>
                "Academica Sinica -- Chinese Tongyong Pinyin (2002)" },
              "notes" =>
              "NOTE: OGC 11-122r1 code `zho_Hani2Latn_AcadSin_2002`" } } }
      end
      let(:input) do
        <<~TEXT
          = Document title
          Author
          :docfile: test.adoc
          :nodoc:
          :novalid:
          :no-isobib:
          :imagesdir: spec/assets

          [#{extension}2text,#{example_file},authorities]
          ----
          [cols="a,a,a,a",options="header"]
          |===
          | Script conversion system authority code | Name in English | Notes | Name en

          {authorities.data.*,key,EOI}
          | {key} | {authorities.data[key]['code']} | {authorities.data[key]['notes']} | {authorities.data[key].name.en}
          {EOI}

          |===
          ----
        TEXT
      end
      let(:output) do
        <<~TEXT
          #{BLANK_HDR}
            <sections>
              <table id='_'>
                <thead>
                  <tr id="_">
                    <th id="_" valign="top" align='left'>Script conversion system authority code</th>
                    <th id="_" valign="top" align='left'>Name in English</th>
                    <th id="_" valign="top" align='left'>Notes</th>
                    <th id="_" valign="top" align='left'>Name en</th>
                  </tr>
                </thead>
                <tbody>
                  <tr id="_">
                    <td id="_" valign="top" align='left'>
                      <p id='_'>acadsin-zho-hani-latn-2002</p>
                    </td>
                    <td id="_" valign="top" align='left'>
                      <p id='_'>acadsin-zho-hani-latn-2002</p>
                    </td>
                    <td id="_" valign="top" align='left'>
                      <note id='_'>
                        <p id='_'>
                          OGC 11-122r1 code
                          <tt>zho_Hani2Latn_AcadSin_2002</tt>
                        </p>
                      </note>
                    </td>
                    <td id="_" valign="top" align='left'>
                      <p id='_'>Academica Sinica\\u2009—\\u2009Chinese Tongyong Pinyin (2002)</p>
                    </td>
                  </tr>
                </tbody>
              </table>
            </sections>
          </metanorma>
        TEXT
      end

      it "correctly renders input" do
        expect(strip_guid(Asciidoctor
          .convert(input, backend: :standoc, header_footer: true)))
          .to be_xml_equivalent_to output
      end
    end

    context "Liquid code snippets" do
      let(:example_content) do
        [{ "name" => "One", "show" => true },
         { "name" => "Two", "show" => true },
         { "name" => "Three", "show" => false }]
      end
      let(:input) do
        <<~TEXT
          = Document title
          Author
          :docfile: test.adoc
          :nodoc:
          :novalid:
          :no-isobib:
          :imagesdir: spec/assets

          [#{extension}2text,#{example_file},my_context]
          ----
          {% for item in my_context %}
          {% if item.show %}
          {{ item.name | upcase }}
          {{ item.name | size }}
          {% endif %}
          {% endfor %}
          ----
        TEXT
      end
      let(:output) do
        <<~TEXT
          #{BLANK_HDR}
          <sections>
            <p id='_'>ONE 3</p>
            <p id='_'>TWO 3</p>
          </sections>
          </metanorma>
        TEXT
      end

      it "renders liquid markup" do
        expect(strip_guid(Asciidoctor
          .convert(input, backend: :standoc, header_footer: true)))
          .to be_xml_equivalent_to output
      end
    end

    context "Date time objects support" do
      let(:example_content) do
        {
          "date" => Date.parse("1889-09-28"),
          "time" => Time.gm(2020, 10, 15, 5, 34),
        }
      end
      let(:input) do
        <<~TEXT
          = Document title
          Author
          :docfile: test.adoc
          :nodoc:
          :novalid:
          :no-isobib:
          :imagesdir: spec/assets

          [#{extension}2text,#{example_file},my_context]
          ----
          {{my_context.time}}

          {{my_context.date}}
          ----
        TEXT
      end
      let(:output) do
        <<~TEXT
          #{BLANK_HDR}
          <sections>
            <p id='_'>2020-10-15 05:34:00 UTC</p>
            <p id='_'>1889-09-28</p>
          </sections>
          </metanorma>
        TEXT
      end

      it "renders liquid markup" do
        expect(strip_guid(Asciidoctor
          .convert(input, backend: :standoc, header_footer: true)))
          .to be_xml_equivalent_to output
      end
    end

    context "Nested files support" do
      let(:example_content) do
        {
          "date" => Date.parse("1889-09-28"),
          "time" => Time.gm(2020, 10, 15, 5, 34),
        }
      end
      let(:parent_file_1) { fixtures_path("parent_file_1.#{extension}") }
      let(:parent_file_2) { fixtures_path("parent_file_2.#{extension}") }
      let(:parent_file_3) { fixtures_path("parent_file_3.#{extension}") }
      let(:input) do
        <<~TEXT
          = Document title
          Author
          :docfile: test.adoc
          :nodoc:
          :novalid:
          :no-isobib:
          :imagesdir: spec/assets

          [#{extension}2text,paths=#{parent_file_1},attribute_names=#{parent_file_2},another_attribute_names=#{parent_file_3}]
          ----
          {% for path in paths %}
          {% for name in attribute_names %}
          {% assign data = path | load_file %}

          == {{ data[name] | split: "-" | last }}: {{ data[name] }}

          {% endfor %}

          {% for another_name in another_attribute_names %}

          == {{ data[another_name] }}

          {% endfor %}

          {% endfor %}
          ----
        TEXT
      end
      let(:output) do
        <<~TEXT
          #{BLANK_HDR}
          <sections>
            <clause id="_" inline-header='false' obligation='normative'>
              <title id="_">main: nested file-main</title>
            </clause>
            <clause id="_" inline-header='false' obligation='normative'>
              <title id="_">main: nested description-main</title>
            </clause>
            <clause id="_" inline-header='false' obligation='normative'>
              <title id="_">nested one-main</title>
            </clause>
            <clause id="_" inline-header='false' obligation='normative'>
              <title id="_">nested two-main</title>
            </clause>
            <clause id="_" inline-header='false' obligation='normative'>
              <title id="_">main: nested2 name-main</title>
            </clause>
            <clause id="_" inline-header='false' obligation='normative'>
              <title id="_">main: nested2 description-main</title>
            </clause>
            <clause id="_" inline-header='false' obligation='normative'>
              <title id="_">nested2 one-main</title>
            </clause>
            <clause id="_" inline-header='false' obligation='normative'>
              <title id="_">nested2 two-main</title>
            </clause>
          </sections>
        TEXT
      end

      it "renders liquid markup" do
        expect(xml_string_content(metanorma_process(input)))
          .to(be_xml_equivalent_to(output))
      end
    end
  end
end
