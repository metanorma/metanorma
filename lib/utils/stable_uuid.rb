require "digest"

module Metanorma
  module Utils
    # Namespace for the deterministic identifier mint: the same name
    # always produces the same UUIDv5.
    STABLE_UUID_NAMESPACE = [
      0x8d, 0x3c, 0x51, 0x93, 0x9e, 0x0c, 0x4f, 0x4d, 0x9c, 0xa3,
      0x71, 0x9c, 0x2b, 0x4f, 0x3e, 0xd2
    ].pack("C*").freeze

    class << self
      # A deterministic identifier: the same parts always produce the
      # same UUID. Recompiling a document must produce the same
      # element ids (isodoc#861 - the random mint made every compile's
      # HTML differ).
      def stable_uuid(*parts)
        digest = Digest::SHA1.new
        digest.update(STABLE_UUID_NAMESPACE)
        digest.update(parts.compact.join("\0"))
        bytes = [digest.hexdigest[0, 32]].pack("H*").bytes
        bytes[6] = (bytes[6] & 0x0f) | 0x50 # version 5
        bytes[8] = (bytes[8] & 0x3f) | 0x80 # RFC 4122 variant
        hex = bytes.pack("C*").unpack1("H32")
        "#{hex[0, 8]}-#{hex[8, 4]}-#{hex[12, 4]}-#{hex[16, 4]}-#{hex[20, 12]}"
      end
    end
  end
end
