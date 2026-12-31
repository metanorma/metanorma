# frozen_string_literal: true

require "spec_helper"

# A relaton-resolved bibitem carries its availability in <uri type="src">
# (and any other typed <uri>): the rendered reference cites it as the
# URL component, in the same "Available at:" form the unresolved
# (plain-text) entries carry, hyperlinked like they are. isodoc#882.
RSpec.describe Metanorma::Presentation do
  let(:input) { <<~INPUT }
    <iso-standard xmlns="http://riboseinc.com/isoxml">
    <bibdata>
    <language>en</language>
    </bibdata>
    <preface><foreword id="_f">
    <p id="_p1"><eref bibitemid="RFC1738"/><eref bibitemid="RFC1738NOURI"/><eref bibitemid="HTML"/></p>
    </foreword></preface>
    <bibliography><references id="_refs" obligation="informative" normative="false"><title>Bibliography</title>
    <bibitem id="RFC1738" type="standard">
      <title type="main">Uniform Resource Locators (URL)</title>
      <uri type="src">https://www.rfc-editor.org/info/rfc1738</uri>
      <docidentifier type="IETF" primary="true">RFC 1738</docidentifier>
      <docidentifier type="DOI">10.17487/RFC1738</docidentifier>
      <docnumber>RFC1738</docnumber>
      <date type="published"><on>1994-12</on></date>
      <contributor><role type="author"/><person><name><formatted-initials language="en" script="Latn">T.</formatted-initials><surname language="en" script="Latn">Berners-Lee</surname><completename language="en" script="Latn">T. Berners-Lee</completename></name></person></contributor>
      <contributor><role type="author"/><person><name><formatted-initials language="en" script="Latn">L.</formatted-initials><surname language="en" script="Latn">Masinter</surname><completename language="en" script="Latn">L. Masinter</completename></name></person></contributor>
      <contributor><role type="author"/><person><name><formatted-initials language="en" script="Latn">M.</formatted-initials><surname language="en" script="Latn">McCahill</surname><completename language="en" script="Latn">M. McCahill</completename></name></person></contributor>
      <contributor><role type="publisher"/><organization><name language="en">RFC Publisher</name></organization></contributor>
      <contributor><role type="authorizer"/><organization><name language="en">RFC Series</name></organization></contributor>
      <status><stage>PROPOSED STANDARD</stage></status>
    </bibitem>
    <bibitem id="RFC1738NOURI" type="standard">
      <title type="main">Uniform Resource Locators (URL)</title>
      <docidentifier type="IETF" primary="true">RFC 1738</docidentifier>
      <docidentifier type="DOI">10.17487/RFC1738</docidentifier>
      <docnumber>RFC1738</docnumber>
      <date type="published"><on>1994-12</on></date>
      <contributor><role type="author"/><person><name><formatted-initials language="en" script="Latn">T.</formatted-initials><surname language="en" script="Latn">Berners-Lee</surname><completename language="en" script="Latn">T. Berners-Lee</completename></name></person></contributor>
      <contributor><role type="publisher"/><organization><name language="en">RFC Publisher</name></organization></contributor>
    </bibitem>
    <bibitem anchor="HTML" id="_html">
      <formattedref format="application/x-isodoc+xml"><em>Hyper Text Markup Language (HTML)</em> Available at: <link target="http://www.w3.org/"/></formattedref>
      <docidentifier>HTML</docidentifier>
      <language>en</language>
      <script>Latn</script>
    </bibitem>
    </references></bibliography>
    </iso-standard>
  INPUT

end
