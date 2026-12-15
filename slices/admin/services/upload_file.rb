# frozen_string_literal: true

require "api_geteway/messaging/avro_codec"
require "api_geteway/excel/content_validator"
require "api_geteway/media/sanitizers/virus_scanner"

module Admin
  module Services
    # Orchestrates the full excel/GeoJSON upload pipeline:
    #   1. Validate content (magic-byte structure check + malware scan)
    #   2. Upload raw file to MinIO via Shrine
    #   3. Persist metadata + enqueue outbox event inside a single DB transaction
    #   4. Fire the Redis publish via the BackgroundDispatcher
    #
    # The dispatcher (step 4) runs synchronously in Phase 1.  Phase 2 will swap
    # the provider to an async Fiber worker without touching this service.
    class UploadFile < APIGeteway::Service
      include Deps[
        "shrine",
        "redis",
        dispatcher: "background.dispatcher",
        excel_files: "repos.excel_file_repo",
        outbox:      "repos.event_outbox_repo"
      ]

      CHANNEL = "file_events"

      def call(file_param:, semester_id: nil, account_id: nil)
        validate_content!(file_param)

        # Namespace the object key by account so files are isolated per uploader.
        # Pattern: excel/<account_id>/<uuid>/<filename>
        location = namespaced_key("excel", account_id, file_param[:filename])
        uploaded = shrine.upload(file_param[:tempfile], :store, location: location)

        file_record, outbox_id = excel_files.transaction do
          record = excel_files.create(
            title:                  file_param[:filename],
            original_filename:      file_param[:filename],
            storage_id:             uploaded.id,
            status:                 "uploaded",
            metadata:               uploaded.metadata,
            semester_id:            semester_id,
            uploaded_by_account_id: account_id
          )
          event_datum = { "file_id" => record.id, "semester_id" => semester_id, "schema_version" => "v1" }
          event = outbox.enqueue(channel: CHANNEL,
                                 payload: APIGeteway::Messaging::AvroCodec.encode_hash("file_event", event_datum))
          [record, event[:id]]
        end

        # Dispatch Redis publish outside the DB transaction.  The outbox relay
        # is the durable backstop and publishes the same Avro envelope.
        fid = file_record.id
        dispatcher.dispatch do
          avro_msg = APIGeteway::Messaging::AvroCodec.encode(
            "file_event",
            { "file_id" => fid, "semester_id" => semester_id, "schema_version" => "v1" }
          )
          redis.publish(CHANNEL, avro_msg)
          outbox.mark_published(outbox_id)
        end

        file_record.id
      end

      private

      def validate_content!(file_param)
        tempfile = file_param[:tempfile]

        error = APIGeteway::Excel::ContentValidator.error_for(
          tempfile,
          filename:      file_param[:filename],
          declared_type: file_param[:type],
          size:          tempfile.size
        )
        throw_failure Failure([:validation_error, [error]]) if error

        scan = APIGeteway::Media::Sanitizers::VirusScanner.scan(tempfile.path)
        throw_failure Failure([:validation_error, [scan[:reason] || "file failed malware scan"]]) unless scan[:clean]
      end

      def namespaced_key(prefix, account_id, filename)
        safe = File.basename(filename.to_s).gsub(/[^\w.\-]/, "_")
        "#{prefix}/#{account_id || 'anonymous'}/#{SecureRandom.uuid}/#{safe}"
      end
    end
  end
end
