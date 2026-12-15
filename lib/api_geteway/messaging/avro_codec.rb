# frozen_string_literal: true

require "avro"
require "base64"
require "json"

module APIGeteway
  module Messaging
    # Encodes and decodes messages using Apache Avro schemas.
    #
    # Wire format (what lands in Redis and in the event_outbox payload column):
    #
    #   JSON envelope:
    #   { "schema": "<name>:v1", "avro": "<base64-encoded Avro binary>" }
    #
    # This keeps the Redis message human-inspectable while embedding a
    # strongly-typed, schema-validated binary payload.  The Python consumer
    # (fastavro) decodes the base64 + binary layer to reconstruct the datum.
    #
    # Schemas are loaded from `schemas/avro/*.avsc` relative to the app root.
    # SCHEMA_DIR can be overridden via the AVRO_SCHEMA_DIR env variable for
    # Docker environments where the schemas dir is mounted separately.
    module AvroCodec
      SCHEMA_DIR = ENV.fetch(
        "AVRO_SCHEMA_DIR",
        File.expand_path("../../../../../schemas/avro", __dir__)
      )

      SCHEMAS = Hash.new do |h, name|
        path = File.join(SCHEMA_DIR, "#{name}.avsc")
        raise KeyError, "Avro schema not found: #{path}" unless File.exist?(path)

        h[name] = Avro::Schema.parse(File.read(path))
      end
      private_constant :SCHEMAS

      # Returns a JSON string (the envelope) suitable for Redis PUBLISH.
      def self.encode(schema_name, datum)
        encode_hash(schema_name, datum).to_json
      end

      # Returns a Ruby Hash suitable for storing as JSONB in the outbox table.
      # The relay calls `.to_json` on this, producing the same wire envelope.
      def self.encode_hash(schema_name, datum)
        {
          "schema" => "#{schema_name}:v1",
          "avro"   => avro_b64(schema_name.to_s, datum)
        }
      end

      # Decodes a JSON-envelope string (as received from Redis) back to a datum Hash.
      # Falls back to plain JSON parsing when the envelope is not present,
      # enabling backward-compatible rollout alongside legacy consumers.
      def self.decode(message_str)
        envelope = JSON.parse(message_str)

        if envelope.key?("avro") && envelope.key?("schema")
          schema_name = envelope["schema"].split(":", 2).first
          avro_binary = Base64.strict_decode64(envelope["avro"])
          reader = Avro::IO::DatumReader.new(SCHEMAS[schema_name])
          decoder = Avro::IO::BinaryDecoder.new(StringIO.new(avro_binary))
          reader.read(decoder)
        else
          envelope  # legacy plain-JSON message
        end
      end

      def self.avro_b64(schema_name, datum)
        schema  = SCHEMAS[schema_name]
        writer  = Avro::IO::DatumWriter.new(schema)
        buf     = StringIO.new
        encoder = Avro::IO::BinaryEncoder.new(buf)
        writer.write(datum, encoder)
        Base64.strict_encode64(buf.string)
      end
      private_class_method :avro_b64
    end
  end
end
