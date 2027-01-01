require "spec_helper"
require "relaton/iso"

RSpec.describe Metanorma::Standoc do
  it "processes simple dl reference" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      [bibliography]
      == Normative References

      [%bibitem]
      === Standard
      id:: iso123
      docid::
      type::: ISO
      id::: ISO 123
      type:: standard
      contributor::
      role::: publisher
      organization:::
      name:::: ISO
      contributor::
      role::: author
      person:::
      name::::
      +
      --
      completename::
      language::: en
      content::: Fred
      --
      contributor::
        role::: author
        person:::
        name::::
          completename::::: Jack

    INPUT
    output = <<~OUTPUT
      <bibliography><references id="_" obligation="informative" normative="true">
        <title id="_">Normative references</title>
        #{NORM_REF_BOILERPLATE}
         <bibitem id="_" anchor="iso123" type="standard">
        <title language="en" type="main">Standard</title>
         <docidentifier type="ISO">ISO 123</docidentifier>
         <contributor>
           <role type="publisher"/>
           <organization>
             <name>ISO</name>
           </organization>
         </contributor>
         <contributor>
           <role type="author"/>
           <person>
             <name><completename language="en">Fred</completename></name>
           </person>
         </contributor>
         <contributor>
           <role type="author"/>
           <person>
             <name><completename>Jack</completename></name>
           </person>
         </contributor>
         <language>en</language>
         <script>Latn</script>
       </bibitem>
      </references>
      </bibliography>
    OUTPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml = xml.at("//xmlns:bibliography")
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to output
  end

  it "processes complex dl reference" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}

      == Clause

      <<ISOTC211>>

      [bibliography]
      == Normative References

      [[ISOTC211]]
      [%bibitem]
      === Other Title
      fetched:: 2019-06-30
      title::
      type::: main
      content::: Geographic information
      title::
      type::: subtitle
      content::: Geographic information subtitle
      language::: en
      script::: Latn
      format::: text/plain
      type:: standard
      docid::
      type::: ISO
      id::: TC211
      primary::: true
      docnumber:: 211
      edition:: 1
      language::
      . en
      . fr
      script:: Latn
      version::
      revision_date::: 2019-04-01
      draft::: draft
      biblionote::
      type::: bibnote
      content:::
      +
      --
      Mark set a major league
      home run record in 1998.
      --
      docstatus::
      stage::: stage
      substage::: substage
      iteration::: iteration
      date::
      type::: issued
      value::: 2014
      date::
      type::: published
      from::: 2014-04
      to::: 2014-05
      date::
      type::: accessed
      value::: 2015-05-20
      abstract::
      content:::
      +
      --
      ISO 19115-1:2014 defines the schema required for ...
      --
      abstract::
      content::: L'ISO 19115-1:2014 définit le schéma requis pour ...
      language::: fr
      script::: Latn
      format::: text/plain
      copyright::
      owner:::
      name:::: International Organization for Standardization
      abbreviation:::: ISO
      url:::: www.iso.org
      from::: 2014
      to::: #{Time.now.year}
      link::
      type::: src
      content::: https://www.iso.org/standard/53798.html
      link::
      type::: obp
      content::: https://www.iso.org/obp/ui/#!iso:std:53798:en
      link::
      type::: rss
      content::: https://www.iso.org/contents/data/standard/05/37/53798.detail.rss
      medium::
      form::: medium form
      size::: medium size
      scale::: medium scale
      place:: bib place
      extent::
      locality:::
      type:::: section
      reference_from:::: 7
      accesslocation::
      . accesslocation1
      . accesslocation2
      classification::
      type::: type
      value::: value
      validity::
      begins::: 2010-10-10
      ends::: 2011-02-03


      ==== Contributor
      organization::
      name::: International Organization for Standardization
      url::: www.iso.org
      abbreviation::: ISO
      subdivision::: division
      role::
      type::: publisher
      description::: Publisher role

      ==== Contributor
      person::
      name:::
      completename::::
      +
      --
      content:: A. Bierman
      language:: en
      --
      affiliation:::
      organization::::
      +
      --
      name:: IETF
      abbreviation:: IETF
      identifier::
      type::: uri
      id::: www.ietf.org
      --
      description:::: Affiliation description
      contact:::
      address::::
      +
      --
      street:: 8 Street St
      city:: City
      postcode:: 123456
      country:: Country
      state:: State
      --
      contact:::
      phone:::: 223322
      role:: author

      ==== Contributor
      organization::
      name::: IETF
      abbreviation::: IETF
      identifier:::
      type:::: uri
      id:::: www.ietf.org
      role:: publisher

      ==== Contributor
      person::
      name:::
      given::::
      formatted_initials::::: A.
      surname:::: Bierman
      affiliation:::
      +
      --
      organization::
      name::: IETF
      abbreviation::: IETF
      description::
      content::: Affiliation description
      language::: en
      script::: Latn
      --
      identifier:::
      type:::: uri
      id:::: www.person.com
      role:: author

      ==== Relation
      type:: updates
      bibitem::
      title::: Geographic information
      formattedref::: ISO 19115:2003
      bib_locality:::
      type:::: page
      reference_from:::: 7
      reference_to:::: 10

      ==== Relation
      type:: updates
      bibitem::
      type::: standard
      formattedref::: ISO 19115:2003/Cor 1:2006
      title::: Geographic information

      ==== Series
      type:: main
      title::
      type::: original
      content::: ISO/IEC FDIS 10118-3
      language::: en
      script::: Latn
      format::: text/plain
      place:: Serie's place
      organization:: Serie's organization
      abbreviation::
      content::: ABVR
      language::: en
      script::: Latn
      from:: 2009-02-01
      to:: 2010-12-20
      number:: serie1234
      partnumber:: part5678

      ==== Series
      type:: alt
      title:: seriestitle
      formattedref::
      content::: serieref
      language::: en
      script::: Latn

    INPUT
    output = <<~OUTPUT
            #{BLANK_HDR}
            <sections>
        <clause id="_" inline-header='false' obligation='normative'>
          <title id="_">Clause</title>
          <p id='_'>
            <eref type='inline' bibitemid='ISOTC211' citeas='TC211'/>
          </p>
        </clause>
            </sections>
      <bibliography><references id="_" obligation="informative" normative="true">
              <title id="_">Normative references</title>
              #{NORM_REF_BOILERPLATE}
                <bibitem id="_" type="standard" anchor="ISOTC211">
                   <fetched/>
                   <title type="main">Geographic information</title>
                   <title language="en" script="Latn" type="subtitle" format="text/plain">Geographic information subtitle</title>
                   <title language="en" type="main">Other Title</title>
                   <uri type="src">https://www.iso.org/standard/53798.html</uri>
                   <uri type="obp">https://www.iso.org/obp/ui/#!iso:std:53798:en</uri>
                   <uri type="rss">https://www.iso.org/contents/data/standard/05/37/53798.detail.rss</uri>
                   <docidentifier type="ISO" primary="true">TC211</docidentifier>
                   <docnumber>211</docnumber>
                   <date type="issued">
                      <on>2014</on>
                   </date>
                   <date type="published">
                      <from>2014-04</from>
                      <to>2014-05</to>
                   </date>
                   <date type="accessed">
                      <on>2015-05-20</on>
                   </date>
                   <contributor>
                      <role type="publisher">
                         <description>Publisher role</description>
                      </role>
                      <organization>
                         <name>International Organization for Standardization</name>
                         <subdivision>
                            <name>division</name>
                         </subdivision>
                         <abbreviation>ISO</abbreviation>
                         <contact><uri>www.iso.org</uri></contact>
                      </organization>
                   </contributor>
                   <contributor>
                      <role type="author"/>
                      <person>
                         <name>
                            <completename language="en">A. Bierman</completename>
                         </name>
                         <affiliation>
                            <description>Affiliation description</description>
                            <organization>
                               <name>IETF</name>
                               <abbreviation>IETF</abbreviation>
                               <identifier type="uri">www.ietf.org</identifier>
                            </organization>
                         </affiliation>
                         <address>
                            <street>8 Street St</street>
                            <city>City</city>
                            <state>State</state>
                            <country>Country</country>
                            <postcode>123456</postcode>
                         </address>
                         <phone type="work">223322</phone>
                      </person>
                   </contributor>
                   <contributor>
                      <role type="publisher"/>
                      <organization>
                         <name>IETF</name>
                         <abbreviation>IETF</abbreviation>
                         <identifier type="uri">www.ietf.org</identifier>
                      </organization>
                   </contributor>
                   <contributor>
                      <role type="author"/>
                      <person>
                         <name>
                            <formatted-initials>A.</formatted-initials>
                            <surname>Bierman</surname>
                         </name>
                         <affiliation>
                            <description language="en" script="Latn">Affiliation description</description>
                            <organization>
                               <name>IETF</name>
                               <abbreviation>IETF</abbreviation>
                            </organization>
                         </affiliation>
                         <identifier type="uri">www.person.com</identifier>
                      </person>
                   </contributor>
                   <edition>1</edition>
                   <version>draft (2019-04-01)</version>
                   <note type="bibnote">Mark set a major league home run record in 1998.</note>
                   <language>en</language>
                   <language>fr</language>
                   <script>Latn</script>
                   <abstract>ISO 19115-1:2014 defines the schema required for …​</abstract>
                   <abstract language="fr" script="Latn" format="text/plain">L’ISO 19115-1:2014 définit le schéma requis pour …​</abstract>
                   <status>
                      <stage>stage</stage>
                      <substage>substage</substage>
                      <iteration>iteration</iteration>
                   </status>
                   <copyright>
                      <from>2014</from>
                      <to>#{Time.now.year}</to>
                      <owner>
                         <organization>
                            <name>International Organization for Standardization</name>
                            <abbreviation>ISO</abbreviation>
                            <contact><uri>www.iso.org</uri></contact>
                         </organization>
                      </owner>
                   </copyright>
                   <relation type="updates">
                      <bibitem>
                         <formattedref>ISO 19115:2003</formattedref>
                         <title>Geographic information</title>
                      </bibitem>
                   </relation>
                   <relation type="updates">
                      <bibitem type="standard">
                         <formattedref>ISO 19115:2003/Cor 1:2006</formattedref>
                         <title>Geographic information</title>
                      </bibitem>
                   </relation>
                   <series type="main">
                      <title language="en" script="Latn" type="original" format="text/plain">ISO/IEC FDIS 10118-3</title>
                      <place>
                         <formattedPlace>Serie’s place</formattedPlace>
                      </place>
                      <organization>Serie’s organization</organization>
                      <abbreviation language="en" script="Latn">ABVR</abbreviation>
                      <from>2009-02-01</from>
                      <to>2010-12-20</to>
                      <number>serie1234</number>
                      <partnumber>part5678</partnumber>
                   </series>
                   <series type="alt">
                      <formattedref language="en" script="Latn">serieref</formattedref>
                      <title>seriestitle</title>
                   </series>
                   <medium>
                      <form>medium form</form>
                      <size>medium size</size>
                      <scale>medium scale</scale>
                   </medium>
                   <place>
                      <formattedPlace>bib place</formattedPlace>
                   </place>
                   <extent>
                      <locality type="section">
                         <referenceFrom>7</referenceFrom>
                      </locality>
                   </extent>
                   <accesslocation>accesslocation1</accesslocation>
                   <accesslocation>accesslocation2</accesslocation>
                   <classification type="type">value</classification>
                   <validity>
                      <validityBegins>2010-10-10</validityBegins>
                      <validityEnds>2011-02-03</validityEnds>
                   </validity>
                </bibitem>
             </references>
          </bibliography>
       </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "processes complex dl reference with dot path keys" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      [bibliography]
      == Normative References

      [[ISOTC211]]
      [%bibitem]
      === {blank}
      fetched:: 2019-06-30
      title::
      title.type:: main
      title.content:: Geographic information
      title::
      title.type:: subtitle
      title.content:: Geographic information subtitle
      title.language:: en
      title.script:: Latn
      title.format:: text/plain
      type:: standard
      docid::
      docid.type:: ISO
      docid.id:: TC211
      docnumber:: 211
      edition:: 1
      language:: en
      language:: fr
      script:: Latn
      version.revision_date:: 2019-04-01
      version.draft:: draft
      biblionote.type:: bibnote
      biblionote.content::
      +
      --
      Mark set a major league
      home run record in 1998.
      --
      docstatus.stage:: stage
      docstatus.substage:: substage
      docstatus.iteration:: iteration
      date::
      date.type:: issued
      date.value:: 2014
      date::
      date.type:: published
      date.from:: 2014-04
      date.to:: 2014-05
      date::
      date.type:: accessed
      date.value:: 2015-05-20
      abstract::
      abstract.content::
      +
      --
      ISO 19115-1:2014 defines the schema required for ...
      --
      abstract::
      abstract.content:: L'ISO 19115-1:2014 définit le schéma requis pour ...
      abstract.language:: fr
      abstract.script:: Latn
      abstract.format:: text/plain
      copyright.owner.name:: International Organization for Standardization
      copyright.owner.abbreviation:: ISO
      copyright.owner.url:: www.iso.org
      copyright.from:: 2014
      copyright.to:: #{Time.now.year}
      link::
      link.type:: src
      link.content:: https://www.iso.org/standard/53798.html
      link::
      link.type:: obp
      link.content:: https://www.iso.org/obp/ui/#!iso:std:53798:en
      link::
      link.type:: rss
      link.content:: https://www.iso.org/contents/data/standard/05/37/53798.detail.rss
      medium::
      medium.form:: medium form
      medium.size:: medium size
      medium.scale:: medium scale
      place:: bib place
      extent.locality.type:: section
      extent.locality.reference_from:: 7
      accesslocation:: accesslocation1
      accesslocation:: accesslocation2
      classification.type:: type
      classification.value:: value
      validity.begins:: 2010-10-10
      validity.ends:: 2011-02-03
      contributor::
      contributor.organization.name:: International Organization for Standardization
      contributor.organization.url:: www.iso.org
      contributor.organization.abbreviation:: ISO
      contributor.organization.subdivision:: division
      contributor.role.type:: publisher
      contributor.role.description:: Publisher role
      contributor::
      contributor.person.name.completename.content:: A. Bierman
      contributor.person.name.completename.language:: en
      contributor.person.affiliation.organization.name:: IETF
      contributor.person.affiliation.organization.abbreviation:: IETF
      contributor.person.affiliation.organization.identifier.type:: uri
      contributor.person.affiliation.organization.identifier.id:: www.ietf.org
      contributor.person.affiliation.description:: Affiliation description
      contributor.person.contact::
      contributor.person.contact.address.street:: 8 Street St
      contributor.person.contact.address.city:: City
      contributor.person.contact.address.postcode:: 123456
      contributor.person.contact.address.country:: Country
      contributor.person.contact.address.state:: State
      contributor.person.contact::
      contributor.person.contact.phone:: 223322
      contributor.role:: author
      contributor::
      contributor.organization.name:: IETF
      contributor.organization.abbreviation:: IETF
      contributor.organization.identifier.type:: uri
      contributor.organization.identifier.id:: www.ietf.org
      contributor.role:: publisher
      contributor::
      contributor.person.name.given.formatted_initials:: A.
      contributor.person.name.surname:: Bierman
      contributor.person.affiliation.organization.name:: IETF
      contributor.person.affiliation.organization.abbreviation:: IETF
      contributor.person.affiliation.description.content:: Affiliation description
      contributor.person.affiliation.description.language:: en
      contributor.person.affiliation.description.script:: Latn
      contributor.person.identifier.type:: uri
      contributor.person.identifier.id:: www.person.com
      contributor.role:: author
      relation::
      relation.type:: updates
      relation.bibitem.title:: Geographic information
      relation.bibitem.formattedref:: ISO 19115:2003
      relation.bibitem.bib_locality.type:: page
      relation.bibitem.bib_locality.reference_from:: 7
      relation.bibitem.bib_locality.reference_to:: 10
      relation::
      relation.type:: updates
      relation.bibitem.type:: standard
      relation.bibitem.title:: Geographic information
      relation.bibitem.formattedref:: ISO 19115:2003/Cor 1:2006
      series::
      series.type:: main
      series.title.type:: original
      series.title.content:: ISO/IEC FDIS 10118-3
      series.title.language:: en
      series.title.script:: Latn
      series.title.format:: text/plain
      series.place:: Serie's place
      series.organization:: Serie's organization
      series.abbreviation.content:: ABVR
      series.abbreviation.language:: en
      series.abbreviation.script:: Latn
      series.from:: 2009-02-01
      series.to:: 2010-12-20
      series.number:: serie1234
      series.partnumber:: part5678
      series::
      series.type:: alt
      series.title:: seriestitle
      series.formattedref.content:: serieref
      series.formattedref.language:: en
      series.formattedref.script:: Latn

    INPUT
    output = <<~OUTPUT
      <bibliography><references id="_" obligation="informative" normative="true">
              <title id="_">Normative references</title>
              #{NORM_REF_BOILERPLATE}
              <bibitem id="_" anchor="ISOTC211" type="standard">
        <fetched/>
        <title type="main">Geographic information</title>
        <title language="en" script="Latn" type="subtitle" format="text/plain">Geographic information subtitle</title>
        <uri type="src">https://www.iso.org/standard/53798.html</uri>
        <uri type="obp">https://www.iso.org/obp/ui/#!iso:std:53798:en</uri>
        <uri type="rss">https://www.iso.org/contents/data/standard/05/37/53798.detail.rss</uri>
        <docidentifier type="ISO">TC211</docidentifier>
        <docnumber>211</docnumber>
        <date type="issued">
          <on>2014</on>
        </date>
        <date type="published">
          <from>2014-04</from>
          <to>2014-05</to>
        </date>
        <date type="accessed">
          <on>2015-05-20</on>
        </date>
        <contributor>
          <role type="publisher"><description>Publisher role</description></role>
          <organization>
            <name>International Organization for Standardization</name>
            <subdivision><name>division</name></subdivision>
            <abbreviation>ISO</abbreviation>
            <contact><uri>www.iso.org</uri></contact>
          </organization>
        </contributor>
        <contributor>
          <role type="author"/>
          <person>
            <name>
              <completename language="en">A. Bierman</completename>
            </name>
            <affiliation>
              <description>Affiliation description</description>
              <organization>
                <name>IETF</name>
                <abbreviation>IETF</abbreviation>
                <identifier type="uri">www.ietf.org</identifier>
              </organization>
            </affiliation>
             <address>
         <street>8 Street St</street>
         <city>City</city>
         <state>State</state>
         <country>Country</country>
         <postcode>123456</postcode>
       </address>
       <phone type="work">223322</phone>
          </person>
        </contributor>
        <contributor>
         <role type="publisher"/>
          <organization>
            <name>IETF</name>
            <abbreviation>IETF</abbreviation>
            <identifier type="uri">www.ietf.org</identifier>
          </organization>
        </contributor>
        <contributor>
          <role type="author"/>
          <person>
            <name>
              <formatted-initials>A.</formatted-initials>
              <surname>Bierman</surname>
            </name>
            <affiliation>
              <description language="en" script="Latn">Affiliation description</description>
              <organization>
                <name>IETF</name>
                <abbreviation>IETF</abbreviation>
              </organization>
            </affiliation>
            <identifier type="uri">www.person.com</identifier>
          </person>
        </contributor>
        <edition>1</edition>
        <version>draft (2019-04-01)</version>
        <note type="bibnote">Mark set a major league
      home run record in 1998.</note>
        <language>en</language>
        <language>fr</language>
        <script>Latn</script>
        <abstract>ISO 19115-1:2014 defines the schema required for …​</abstract>
        <abstract language="fr" script="Latn" format="text/plain">L’ISO 19115-1:2014 définit le schéma requis pour …​</abstract>
        <status>
          <stage>stage</stage>
          <substage>substage</substage>
          <iteration>iteration</iteration>
        </status>
        <copyright>
          <from>2014</from>
          <to>#{Time.now.year}</to>
          <owner>
            <organization>
              <name>International Organization for Standardization</name>
              <abbreviation>ISO</abbreviation>
              <contact><uri>www.iso.org</uri></contact>
            </organization>
          </owner>
        </copyright>
        <relation type="updates">
          <bibitem>
            <formattedref>ISO 19115:2003</formattedref>
            <title>Geographic information</title>
          </bibitem>
        </relation>
        <relation type="updates">
          <bibitem type="standard">
            <formattedref>ISO 19115:2003/Cor 1:2006</formattedref>
            <title>Geographic information</title>
          </bibitem>
        </relation>
        <series type="main">
          <title type="original" format="text/plain" language="en" script="Latn">ISO/IEC FDIS 10118-3</title>
          <place>
               <formattedPlace>Serie’s place</formattedPlace>
            </place>
          <organization>Serie’s organization</organization>
          <abbreviation language="en" script="Latn">ABVR</abbreviation>
          <from>2009-02-01</from>
          <to>2010-12-20</to>
          <number>serie1234</number>
          <partnumber>part5678</partnumber>
        </series>
        <series type="alt">
          <formattedref language="en" script="Latn">serieref</formattedref>
          <title>seriestitle</title>
        </series>
        <medium>
          <form>medium form</form>
          <size>medium size</size>
          <scale>medium scale</scale>
        </medium>
        <place>
            <formattedPlace>bib place</formattedPlace>
         </place>
        <extent>
        <locality type="section">
          <referenceFrom>7</referenceFrom>
          </locality>
        </extent>
        <accesslocation>accesslocation1</accesslocation>
        <accesslocation>accesslocation2</accesslocation>
        <classification type="type">value</classification>
        <validity>
          <validityBegins>2010-10-10</validityBegins>
          <validityEnds>2011-02-03</validityEnds>
        </validity>
      </bibitem></references></bibliography>
    OUTPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml = xml.at("//xmlns:bibliography")
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to output
  end

  it "processes mix of dl and default references" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}

      == Section

      === Subsection

      [bibliography]
      === Normative References

      * [[[A, B]]], Title

      [%bibitem]
      ==== Standard
      id:: iso123
      docid::
      type::: ISO
      id::: ISO 123
      type:: standard
      contributor::
      role::: publisher
      organization:::
      name:::: ISO
      contributor::
      role::: author
      person:::
      name::::
      +
      --
      completename::
      language::: en
      content::: Fred
      --
      contributor::
      role::: author
      person:::
      name::::
      completename::::: Jack

    INPUT
    output = <<~OUTPUT
      #{BLANK_HDR}
           <sections>
         <clause id="_" inline-header='false' obligation='normative'>
           <title id="_">Section</title>
           <clause id="_" inline-header='false' obligation='normative'>
             <title id="_">Subsection</title>
           </clause>
           <references id="_" obligation='informative'  normative="true">
             <title id="_">Normative References</title>
             <bibitem id="_" anchor="A">
               <formattedref format='application/x-isodoc+xml'>Title</formattedref>
               <docidentifier>B</docidentifier>
               <language>en</language>
               <script>Latn</script>
             </bibitem>
             <bibitem id="_" anchor="iso123" type='standard'>
               <title language="en" type="main">Standard</title>
               <docidentifier type='ISO'>ISO 123</docidentifier>
               <contributor>
                 <role type='publisher'/>
                 <organization>
                   <name>ISO</name>
                 </organization>
               </contributor>
               <contributor>
                 <role type='author'/>
                 <person>
                   <name>
                     <completename language='en'>Fred</completename>
                   </name>
                 </person>
               </contributor>
               <contributor>
                 <role type='author'/>
                 <person>
                   <name>
                     <completename>Jack</completename>
                   </name>
                 </person>
               </contributor>
               <language>en</language>
               <script>Latn</script>
             </bibitem>
           </references>
         </clause>
       </sections>
      </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "preserves an ampersand in a document identifier when processing spans" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}

      [bibliography]
      == Normative References

      * [[[kinematics, P&AS]]], span:title[Kinematics]
    INPUT
    xml = Moxml.new(:leptris).parse(Asciidoctor.convert(input, *OPTIONS))
    ns = { "s" => "https://www.metanorma.org/ns/standoc" }
    expect(xml.xpath("//s:bibitem/s:docidentifier", ns).map(&:text))
      .to eq(["P&AS"])
  end

  it "keeps formatted identifiers as plain text in references and citations" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      == Section

      See <<a>>.

      [bibliography]
      == Normative References

      * [[[a, ISO _123_]]], span:title[T]
    INPUT
    xml = Moxml.new(:leptris).parse(Asciidoctor.convert(input, *OPTIONS))
    ns = { "s" => "https://www.metanorma.org/ns/standoc" }
    aggregate_failures do
      expect(xml.at("//s:bibitem/s:docidentifier", ns).children.to_xml)
        .to eq("ISO 123")
      expect(xml.at("//s:eref[@bibitemid='a']", ns)["citeas"])
        .to eq("ISO\u00A0123")
    end
  end

  it "processes microformatting of formatted references" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}

      [bibliography]
      == Normative References

      * [[[A, B]]], span:surname[Wozniak], span:initials[S.], span:surname[Jobs], span:givenname[Steve] & span:surname[Hoover], span:initials[J.] span:givenname[Edgar]. span:date.issued[1991-1992]. span:date[1996-01-02]. span:title[_Work_]. span:in_surname.editor[Gates], span:in_initials.editor[W. H] & span:in_organization[UNICEF], span:in_title[Collected Essays]. _span:series[Bibliographers Anonymous]_. span:edition[4], span:version[draft]. span:note[Also available in paperback.] span:note.display[Disclaimer: no notes harmed in the production of this reference.] span:docid.ISO[ISO 1234]. span:pubplace[Geneva]: span:publisher[International Standardization Organization]. span:uri.citation[http://www.example.com]. span:volume[4] span:issue[2–3] span:pages[12-13] span:pages[19]. span:type[inbook] span:classification[A] span:classification.B[C] span:classification[D] span:abstract[This is a _journey_ into sound] image:spec/examples/rice_images/rice_image1.png[] image:spec/examples/rice_images/rice_image3_1.png[] span:keyword[key word] span:keyword[word key] span:language[ja] span:script[Latn] span:locale[CH]
    INPUT
    output = <<~OUTPUT
      <bibliography>
         <references id="_" normative="true" obligation="informative">
            <title id="_">Normative references</title>
            <p id="_">The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document. For dated references, only the edition cited applies. For undated references, the latest edition of the referenced document (including any amendments) applies.</p>
            <bibitem anchor="A" id="_" type="inbook">
               <formattedref format="application/x-isodoc+xml">
                  Wozniak, S., Jobs, Steve &amp; Hoover, J. Edgar. 1991-1992. 1996-01-02.
                  <em>Work</em>
                  . Gates, W. H &amp; UNICEF, Collected Essays.
                  <em>Bibliographers Anonymous</em>
                  . 4, draft. Also available in paperback. Disclaimer: no notes harmed in the production of this reference. ISO 1234. Geneva: International Standardization Organization.
                  <link target="http://www.example.com"/>
                  . 4 2–3 12-13 19. A C D This is a
                  <em>journey</em>
                  into sound key word word key ja Latn CH
               </formattedref>
               <title>
                  <em>Work</em>
               </title>
               <uri type="citation">http://www.example.com</uri>
               <docidentifier type="ISO">ISO 1234</docidentifier>
               <docidentifier>B</docidentifier>
               <date type="issued">
                  <from>1991</from>
                  <to>1992</to>
               </date>
               <date type="published">
                  <on>1996-01-02</on>
               </date>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <formatted-initials>S.</formatted-initials>
                        <surname>Wozniak</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <forename>Steve</forename>
                        <surname>Jobs</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <forename>J.</forename>
                        <forename>Edgar</forename>
                        <surname>Hoover</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="publisher"/>
                  <organization>
                     <name>International Standardization Organization</name>
                  </organization>
               </contributor>
               <edition>4</edition>
               <version>draft</version>
               <note>Also available in paperback.</note>
               <note type="display">Disclaimer: no notes harmed in the production of this reference.</note>
               <language>ja</language>
               <script>Latn</script>
               <locale>CH</locale>
               <abstract>
                  This is a
                  <em>journey</em>
                  into sound
               </abstract>
               <place><formattedPlace>Geneva</formattedPlace></place>
               <relation type="includedIn">
                  <bibitem type="book">
                     <title>Collected Essays</title>
                     <contributor>
                        <role type="editor"/>
                        <person>
                           <name>
                              <formatted-initials>W. H</formatted-initials>
                              <surname>Gates</surname>
                           </name>
                        </person>
                     </contributor>
                     <contributor>
                        <role type="author"/>
                        <organization>
                           <name>UNICEF</name>
                        </organization>
                     </contributor>
                     <series>
                        <title>Bibliographers Anonymous</title>
                     </series>
                  </bibitem>
               </relation>
               <extent>
                  <locality type="volume">
                     <referenceFrom>4</referenceFrom>
                  </locality>
                  <locality type="issue">
                     <referenceFrom>2</referenceFrom>
                     <referenceTo>3</referenceTo>
                  </locality>
                  <locality type="page">
                     <referenceFrom>12</referenceFrom>
                     <referenceTo>13</referenceTo>
                  </locality>
                  <locality type="page">
                     <referenceFrom>19</referenceFrom>
                  </locality>
               </extent>
               <classification>A</classification>
               <classification type="B">C</classification>
               <classification>D</classification>
               <keyword><vocab>key word</vocab></keyword>
               <keyword><vocab>word key</vocab></keyword>
               <depiction>
                  <image src="spec/examples/rice_images/rice_image1.png" mimetype="image/png" height="auto" width="auto" filename="spec/examples/rice_images/rice_image1.png"/>
               </depiction>
               <depiction>
                  <image src="spec/examples/rice_images/rice_image3_1.png" mimetype="image/png" height="auto" width="auto" filename="spec/examples/rice_images/rice_image3_1.png"/>
               </depiction>
            </bibitem>
         </references>
      </bibliography>
    OUTPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml = xml.at("//xmlns:bibliography")
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to output
  end

  it "processes microformatting of full names references" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}

      [bibliography]
      == Normative References

      * [[[A, B]]], span:surname[Wozniak], span:initials[S.] span:fullname[A.D. Hope] span:fullname[A D Navarro Cortez] span:fullname[A. D. Hope] & span:surname[Jobs], span:givenname[Steve]. span:title[_Work_]. span:in_surname.editor[Gates], span:in_initials.editor[W. H] span:in_fullname.editor[J. Edgar Hoover] & span:in_fullname.editor[UNICEF], span:in_title[Collected Essays].
    INPUT
    output = <<~OUTPUT
      <bibliography>
        <references id="_" normative="true" obligation="informative">
          <title id="_">Normative references</title>
          <p id="_">The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document. For dated references, only the edition cited applies. For undated references, the latest edition of the referenced document (including any amendments) applies.</p>
          <bibitem id="_" anchor="A">
            <formattedref format="application/x-isodoc+xml">Wozniak, S. A.D. Hope A D Navarro Cortez A. D. Hope &amp; Jobs, Steve. <em>Work</em>. Gates, W. H J. Edgar Hoover &amp; UNICEF, Collected Essays.</formattedref>
            <title>
              <em>Work</em>
            </title>
            <docidentifier>B</docidentifier>
            <contributor>
              <role type="author"/>
              <person>
                <name>
                  <formatted-initials>S.</formatted-initials>
                  <surname>Wozniak</surname>
                </name>
              </person>
            </contributor>
            <contributor>
              <role type="author"/>
              <person>
                <name>
                  <formatted-initials>A. D.</formatted-initials>
                  <surname>Hope</surname>
                </name>
              </person>
            </contributor>
            <contributor>
              <role type="author"/>
              <person>
                <name>
                  <forename>A</forename>
                  <forename>D</forename>
                  <forename>Navarro</forename>
                  <surname>Cortez</surname>
                </name>
              </person>
            </contributor>
            <contributor>
              <role type="author"/>
              <person>
                <name>
                  <formatted-initials>A. D.</formatted-initials>
                  <surname>Hope</surname>
                </name>
              </person>
            </contributor>
            <contributor>
              <role type="author"/>
              <person>
                <name>
                  <forename>Steve</forename>
                  <surname>Jobs</surname>
                </name>
              </person>
            </contributor>
            <language>en</language>
            <script>Latn</script>
            <relation type="includedIn">
              <bibitem type="misc">
                <title>Collected Essays</title>
                <contributor>
                  <role type="editor"/>
                  <person>
                    <name>
                      <formatted-initials>W. H</formatted-initials>
                      <surname>Gates</surname>
                    </name>
                  </person>
                </contributor>
                <contributor>
                  <role type="editor"/>
                  <person>
                    <name>
                      <forename>J.</forename>
                      <forename>Edgar</forename>
                      <surname>Hoover</surname>
                    </name>
                  </person>
                </contributor>
                <contributor>
                  <role type="editor"/>
                  <person>
                    <name>
                      <surname>UNICEF</surname>
                    </name>
                  </person>
                </contributor>
              </bibitem>
            </relation>
          </bibitem>
        </references>
      </bibliography>
    OUTPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml = xml.at("//xmlns:bibliography")
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to output
  end

  it "processes both organisations and full names references" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}

      [bibliography]
      == Normative References

      * [[[A, B]]], span:organization[Decentralized Identity Foundation] span:organization[North Atlantic Treaty Organization] span:surname[Wozniak], span:initials[S.] span:fullname[A.D. Hope] span:fullname[A D Navarro Cortez] span:fullname[A. D. Hope] & span:surname[Jobs], span:givenname[Steve]. span:title[_Work_]. span:in_surname.editor[Gates], span:in_initials.editor[W. H] span:in_fullname.editor[J. Edgar Hoover] & span:in_fullname.editor[UNICEF], span:in_title[Collected Essays].
    INPUT
    output = <<~OUTPUT
      <bibliography>
         <references id="_" normative="true" obligation="informative">
            <title id="_">Normative references</title>
            <p id="_">The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document. For dated references, only the edition cited applies. For undated references, the latest edition of the referenced document (including any amendments) applies.</p>
            <bibitem anchor="A" id="_">
               <formattedref format="application/x-isodoc+xml">
                  Decentralized Identity Foundation North Atlantic Treaty Organization Wozniak, S. A.D. Hope A D Navarro Cortez A. D. Hope &amp; Jobs, Steve.
                  <em>Work</em>
                  . Gates, W. H J. Edgar Hoover &amp; UNICEF, Collected Essays.
               </formattedref>
               <title>
                  <em>Work</em>
               </title>
               <docidentifier>B</docidentifier>
               <contributor>
                  <role type="author"/>
                  <organization>
                     <name>Decentralized Identity Foundation</name>
                  </organization>
               </contributor>
               <contributor>
                  <role type="author"/>
                  <organization>
                     <name>North Atlantic Treaty Organization</name>
                  </organization>
               </contributor>
               <contributor>
                   <role type="author"/>
                   <person>
                      <name>
                         <formatted-initials>S.</formatted-initials>
                         <surname>Wozniak</surname>
                      </name>
                   </person>
                </contributor>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <formatted-initials>A. D.</formatted-initials>
                        <surname>Hope</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <forename>A</forename>
                        <forename>D</forename>
                        <forename>Navarro</forename>
                        <surname>Cortez</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <formatted-initials>A. D.</formatted-initials>
                        <surname>Hope</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <forename>Steve</forename>
                        <surname>Jobs</surname>
                     </name>
                  </person>
               </contributor>
               <language>en</language>
               <script>Latn</script>
               <relation type="includedIn">
                  <bibitem type="misc">
                     <title>Collected Essays</title>
                     <contributor>
                        <role type="editor"/>
                        <person>
                           <name>
                              <formatted-initials>W. H</formatted-initials>
                              <surname>Gates</surname>
                           </name>
                        </person>
                     </contributor>
                     <contributor>
                        <role type="editor"/>
                        <person>
                           <name>
                              <forename>J.</forename>
                              <forename>Edgar</forename>
                              <surname>Hoover</surname>
                           </name>
                        </person>
                     </contributor>
                     <contributor>
                        <role type="editor"/>
                        <person>
                           <name>
                              <surname>UNICEF</surname>
                           </name>
                        </person>
                     </contributor>
                  </bibitem>
               </relation>
            </bibitem>
         </references>
      </bibliography>
    OUTPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml = xml.at("//xmlns:bibliography")
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to output
  end

  it "aborts on missing surname in span notation" do
    input = <<~INPUT
      #{VALIDATING_BLANK_HDR}

      [bibliography]
      == Bibliography
      * [[[ferre-bigorra,1]]],
      span:initials[J.]
      span:title[The adoption of urban digital twins].
      span:type[inproceedings]
      In: span:in_title[Cities].
      vol. span:volume[131],
      pp. span:page[103905],
      span:date[2022].
      doi: span:uri.doi[10.1016/j.cities.2022.103905].
    INPUT
    FileUtils.rm_f "test.xml"
    FileUtils.rm_f "test.diagnostics.json"
    begin
      expect do
        Asciidoctor.convert(input, *OPTIONS)
      end.to raise_error(SystemExit)
    rescue SystemExit, RuntimeError
    end
    expect(diagnostics_text)
      .to include("Missing surname: issue with bibliographic markup in " \
                  "\"The adoption of urban digital twins\"")
    expect(File.exist?("test.xml")).to be false
  end

  it "supplies missing docidentifier in span notation" do
    input = <<~INPUT
      #{VALIDATING_BLANK_HDR}

      [bibliography]
      == Bibliography
      * [[[ferre-bigorra,1]]],
      span:initials[J.]
      span:title[The adoption of urban digital twins].
      span:type[inproceedings]
      In: span:in_title[Cities].
      vol. span:volume[131],
      pp. span:page[103905],
      span:date[2022].
      doi: span:uri.doi[10.1016/j.cities.2022.103905].
    INPUT
    FileUtils.rm_f "test.xml"
    FileUtils.rm_f "test.diagnostics.json"
    begin
      expect do
        Asciidoctor.convert(input, *OPTIONS)
      end.to raise_error(SystemExit)
    rescue SystemExit, RuntimeError
    end
    expect(diagnostics_text)
      .to include("Missing surname: issue with bibliographic markup in " \
                  "\"The adoption of urban digital twins\"")
    expect(File.exist?("test.xml")).to be false
  end

  it "supplies missing script in span notation" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}

      [bibliography]
      == Normative References

      * [[[A, B]]], span:surname[Wozniak], span:initials[S.] span:title[_Work_]. span:language[el]
    INPUT
    output = <<~OUTPUT
          <bibliography>
         <references id="_" normative="true" obligation="informative">
            <title id="_">Normative references</title>
            <p id="_">The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document. For dated references, only the edition cited applies. For undated references, the latest edition of the referenced document (including any amendments) applies.</p>
            <bibitem anchor="A" id="_">
               <formattedref format="application/x-isodoc+xml">
                  Wozniak, S.
                  <em>Work</em>
                  . el
               </formattedref>
               <title>
                  <em>Work</em>
               </title>
               <docidentifier>B</docidentifier>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <formatted-initials>S.</formatted-initials>
                        <surname>Wozniak</surname>
                     </name>
                  </person>
               </contributor>
               <language>el</language>
               <script>Grek</script>
            </bibitem>
         </references>
      </bibliography>
    OUTPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml = xml.at("//xmlns:bibliography")
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to output
  end

  it "keeps Relaton fixture versions intact during a cached lookup" do
    versions = "spec/relatondb/cache/v2/rows/_v/_versions.json"
    original = File.binread(versions)
    expect(JSON.parse(original)).to include("iso", "bsi", "ietf")

    xml = Asciidoctor.convert(<<~INPUT, *OPTIONS)
      #{LOCAL_ONLY_CACHED_ISOBIB_BLANK_HDR}
      [bibliography]
      == Bibliography

      * [[[ref1,doi:10.1515/9783110889406.257]]] _Standard_
    INPUT
    expect(xml).to include("Gender and public space in a bilingual school")
    expect(File.binread(versions)).to eq(original)
  end

  it "emends citations through span notation" do
    input = <<~INPUT
      #{LOCAL_ONLY_CACHED_ISOBIB_BLANK_HDR}
      == Section

      [bibliography]
      == Bibliography

      * [[[ref1,doi:10.1515/9783110889406.257]]] _Standard_
    INPUT
    output = <<~OUTPUT
        #{BLANK_HDR}
         <sections>
           <clause id="_" inline-header="false" obligation="normative">
             <title id="_">Section</title>
           </clause>
         </sections>
        <bibliography>
           <references id="_" normative="false" obligation="informative">
              <title id="_">Bibliography</title>
              <bibitem id="_" type="inbook" anchor="ref1">
                 <fetched/>
                  <title script="Latn" type="main">Gender and public space in a bilingual school</title>
                  <uri type="DOI">https://doi.org/10.1515/9783110889406.257</uri>
                  <uri type="src">https://www.degruyterbrill.com/document/doi/10.1515/9783110889406.257/html</uri>
                  <docidentifier type="DOI" primary="true">10.1515/9783110889406.257</docidentifier>
                  <docidentifier type="ISBN" primary="false">9783110170269</docidentifier>
                  <docidentifier type="ISBN" primary="false">9783110889406</docidentifier>
                  <date type="issued">
                     <on>2001-12-31</on>
                  </date>
                  <date type="published">
                     <on>2001-12-31</on>
                  </date>
                  <contributor>
                     <role type="author"/>
                     <person>
                        <name>
                           <forename language="en" script="Latn">Monica</forename>
                           <surname language="en" script="Latn">Heller</surname>
                        </name>
                     </person>
                  </contributor>
                  <contributor>
                     <role type="publisher"/>
                     <organization>
                        <name>DE GRUYTER MOUTON</name>
                     </organization>
                  </contributor>
                  <language>en</language>
                  <script>Latn</script>
                  <relation type="includedIn">
                     <bibitem>
                        <title>Multilingualism, Second Language Learning, and Gender</title>
                        <contributor>
                           <role type="editor"/>
                           <person>
                              <name>
                                 <forename language="en" script="Latn">Aneta</forename>
                                 <surname language="en" script="Latn">Pavlenko</surname>
                              </name>
                           </person>
                        </contributor>
                        <contributor>
                           <role type="editor"/>
                           <person>
                              <name>
                                 <forename language="en" script="Latn">Adrian</forename>
                                 <surname language="en" script="Latn">Blackledge</surname>
                              </name>
                           </person>
                        </contributor>
                        <contributor>
                           <role type="editor"/>
                           <person>
                              <name>
                                 <forename language="en" script="Latn">Ingrid</forename>
                                 <surname language="en" script="Latn">Piller</surname>
                              </name>
                           </person>
                        </contributor>
                        <contributor>
                           <role type="editor"/>
                           <person>
                              <name>
                                 <forename language="en" script="Latn">Marya</forename>
                                 <surname language="en" script="Latn">Teutsch-Dwyer</surname>
                              </name>
                           </person>
                        </contributor>
                     </bibitem>
                  </relation>
                  <extent>
                     <locality type="page">
                        <referenceFrom>257</referenceFrom>
                        <referenceTo>282</referenceTo>
                     </locality>
                  </extent>
               </bibitem>
            </references>
         </bibliography>
      </metanorma>

    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output

    input = <<~INPUT
      #{LOCAL_ONLY_CACHED_ISOBIB_BLANK_HDR}
      == Section

      [bibliography]
      == Bibliography

      * [[[ref2,doi:10.1515/9783110889406.257]]] span:surname.editor[Johnson] span:givenname.editor[Boris] span:pubplace[Vienna] span:volume[2] span:in_title[Nested Title] span:in_surname.editor[Jones] span:in_givenname.editor[John] span:in_surname.editor[James] span:in_givenname.editor[Jim] span:date.issued[1234] span:type[book] span:docid.doi[DOI-ANON]
    INPUT
    output = <<~OUTPUT
        #{BLANK_HDR}
                  <sections>
            <clause id="_" inline-header="false" obligation="normative">
               <title id="_">Section</title>
            </clause>
         </sections>
         <bibliography>
            <references id="_" normative="false" obligation="informative">
               <title id="_">Bibliography</title>
               <bibitem id="_" type="book" anchor="ref2">
                  <docidentifier type="DOI">DOI-ANON</docidentifier>
                  <docidentifier type="ISBN">9783110170269</docidentifier>
                  <docidentifier type="ISBN">9783110889406</docidentifier>
                  <date type="issued">
                     <on>1234</on>
                  </date>
                   <contributor>
                      <role type="editor"/>
                      <person>
                         <name>
                            <forename>Boris</forename>
                            <surname>Johnson</surname>
                         </name>
                      </person>
                   </contributor>
                   <language>en</language>
                   <script>Latn</script>
                   <place><formattedPlace>Vienna</formattedPlace></place>
                   <relation type="includedIn">
                     <bibitem type="misc">
                        <title>Nested Title</title>
                        <contributor>
                           <role type="editor"/>
                           <person>
                              <name>
                                 <forename>John</forename>
                                 <surname>Jones</surname>
                              </name>
                           </person>
                        </contributor>
                        <contributor>
                           <role type="editor"/>
                           <person>
                              <name>
                                 <forename>Jim</forename>
                                 <surname>James</surname>
                              </name>
                           </person>
                        </contributor>
                     </bibitem>
                  </relation>
                  <extent>
                     <locality type="volume">
                        <referenceFrom>2</referenceFrom>
                     </locality>
                  </extent>
               </bibitem>
            </references>
         </bibliography>
      </metanorma>
    OUTPUT

    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output

    input = <<~INPUT
      #{LOCAL_ONLY_CACHED_ISOBIB_BLANK_HDR}
      == Section

      [bibliography]
      == Bibliography

      * [[[ref2,amend(doi:10.1515/9783110889406.257)]]] span:surname.editor[Johnson] span:givenname.editor[Boris] span:pubplace[Vienna] span:volume[2] span:in_title[Nested Title] span:in_surname.editor[Jones] span:in_givenname.editor[John] span:in_surname.editor[James] span:in_givenname.editor[Jim] span:date.issued[1234] span:type[book] span:docid.DOI[DOI-ANON]
    INPUT

    output = <<~OUTPUT
         #{BLANK_HDR}
         <sections>
            <clause id="_" inline-header="false" obligation="normative">
              <title id="_">Section</title>
            </clause>
          </sections>
         <bibliography>
            <references id="_" normative="false" obligation="informative">
               <title id="_">Bibliography</title>
               <bibitem id="_" type="book" anchor="ref2">
                  <fetched/>
                  <title type="main" script="Latn">Gender and public space in a bilingual school</title>
                  <uri type="DOI">https://doi.org/10.1515/9783110889406.257</uri>
                  <uri type="src">https://www.degruyterbrill.com/document/doi/10.1515/9783110889406.257/html</uri>
                  <docidentifier type="DOI">DOI-ANON</docidentifier>
                  <docidentifier type="ISBN">9783110170269</docidentifier>
                  <docidentifier type="ISBN">9783110889406</docidentifier>
                  <date type="issued">
                     <on>1234</on>
                  </date>
                  <date type="published">
                     <on>2001-12-31</on>
                  </date>
                  <contributor>
                     <role type="author"/>
                     <person>
                        <name>
                           <forename language="en" script="Latn">Monica</forename>
                           <surname language="en" script="Latn">Heller</surname>
                        </name>
                     </person>
                  </contributor>
                  <contributor>
                     <role type="publisher"/>
                     <organization>
                        <name>DE GRUYTER MOUTON</name>
                     </organization>
                  </contributor>
                   <contributor>
                      <role type="editor"/>
                      <person>
                         <name>
                            <forename>Boris</forename>
                            <surname>Johnson</surname>
                         </name>
                      </person>
                   </contributor>
                   <language>en</language>
                   <script>Latn</script>
                   <relation type="includedIn">
                     <bibitem type="misc">
                        <title>Nested Title</title>
                        <contributor>
                           <role type="editor"/>
                           <person>
                              <name>
                                 <forename>John</forename>
                                 <surname>Jones</surname>
                              </name>
                           </person>
                        </contributor>
                        <contributor>
                           <role type="editor"/>
                           <person>
                              <name>
                                 <forename>Jim</forename>
                                 <surname>James</surname>
                              </name>
                           </person>
                        </contributor>
                     </bibitem>
                  </relation>
                  <place><formattedPlace>Vienna</formattedPlace></place>
                  <extent>
                     <localityStack>
                        <locality type="page">
                           <referenceFrom>257</referenceFrom>
                           <referenceTo>282</referenceTo>
                        </locality>
                        <locality type="volume">
                           <referenceFrom>2</referenceFrom>
                        </locality>
                     </localityStack>
                  </extent>
               </bibitem>
            </references>
         </bibliography>
      </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "merges uri span overrides into a fetched reference" do
    input = <<~INPUT
      #{LOCAL_ONLY_CACHED_ISOBIB_BLANK_HDR}
      == Section

      [bibliography]
      == Bibliography

      * [[[ref2,amend(doi:10.1515/9783110889406.257)]]] span:uri.src[https://example.org/override]
    INPUT
    xml = Moxml.new(:leptris).parse(Asciidoctor.convert(input, *OPTIONS))
    ns = { "s" => "https://www.metanorma.org/ns/standoc" }
    expect(xml.xpath("//s:bibitem/s:uri[@type = 'src']", ns).map(&:text))
      .to eq(["https://example.org/override"])
  end

  it "merges an untyped uri span override into a fetched reference" do
    input = <<~INPUT
      #{LOCAL_ONLY_CACHED_ISOBIB_BLANK_HDR}
      == Section

      [bibliography]
      == Bibliography

      * [[[ref2,amend(doi:10.1515/9783110889406.257)]]] span:uri[https://example.org/override]
    INPUT
    xml = Moxml.new(:leptris).parse(Asciidoctor.convert(input, *OPTIONS))
    ns = { "s" => "https://www.metanorma.org/ns/standoc" }
    expect(xml.xpath("//s:bibitem/s:uri[@type = 'src']", ns).map(&:text))
      .to eq(["https://example.org/override"])
  end
end
