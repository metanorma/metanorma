# frozen_string_literal: true

# mn-requirements' own spec normalization, carried over from its
# spec/spec_helper.rb. The root spec/spec_helper.rb strip_guid is the standoc
# one (GUID-shaped ids, then Zs escaping); the requirement goldens were
# authored against this normalization, which also strips the semx-id /
# original-id / source / target / container link attributes that requirement
# modelling emits. Mixed into the requirements example groups only, so the
# standoc specs keep their own strip_guid.
#
# The original pattern matched ` id="_<guid>` without the closing quote but
# replaced it with ` id="_"` (closing quote included), turning every id into
# the ill-formed `id="_""` — canon then recovers the fragment into garbage
# and the comparison reports a structural mismatch. The quote is matched here.
module RequirementsSpecHelpers
  GUID = "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"

  def strip_guid(xml)
    xml.gsub(%r( id="_#{GUID}")o, ' id="_"')
      .gsub(%r{ semx-id="[^"]*"}, "")
      .gsub(%r{ original-id="_[^"]+"}, ' original-id="_"')
      .gsub(%r{ source="_[^"]+"}, ' source="_"')
      .gsub(%r{ target="_[^"]+"}, ' target="_"')
      .gsub(%r{ container="_[^"]+"}, ' container="_"')
      .gsub(%r{ schema-version=['"][^'"]+['"]}, "")
      .gsub(%r{<fetched>[^<]+</fetched>}, "<fetched/>")
  end
end

# Separator-agnostic: the file_path metadata carries OS-native separators.
RSpec.configure do |config|
  config.include RequirementsSpecHelpers,
                 file_path: %r{spec[/\\]metanorma[/\\]requirements[/\\]}
end
