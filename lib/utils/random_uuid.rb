require "securerandom"
require_relative "../metanorma/context"

module Metanorma
  module Utils
    # Entropy buffer for identifier generation: document compiles create
    # hundreds of thousands of random identifiers, and an OS entropy read
    # per identifier dominated compile CPU. Draw from a pooled SecureRandom
    # block instead, refilled as it drains.
    RAND_POOL_BYTES = 65_536

    class << self
      def random_uuid
        bytes = draw_pooled_bytes

        bytes.setbyte(6, (bytes.getbyte(6) & 0x0f) | 0x40)
        bytes.setbyte(8, (bytes.getbyte(8) & 0x3f) | 0x80)
        hex = bytes.unpack1("H32")
        "#{hex[0, 8]}-#{hex[8, 4]}-#{hex[12, 4]}-#{hex[16, 4]}-#{hex[20, 12]}"
      end

      private

      # The pool belongs to the Ractor: threads of one Ractor share it
      # under the per-Ractor lock; another Ractor draws its own.
      def draw_pooled_bytes
        context = Metanorma::Context.current
        context.synchronize(:metanorma_rand_pool) do
          pool = context.fetch(:metanorma_rand_pool) { +"" }
          if pool.bytesize < 16
            pool.replace(SecureRandom.random_bytes(RAND_POOL_BYTES))
          end
          pool.byteslice(0, 16).tap { pool.replace(pool.byteslice(16..)) }
        end
      end
    end
  end
end
