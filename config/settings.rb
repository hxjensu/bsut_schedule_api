# frozen_string_literal: true

module APIGeteway
  class Settings < Hanami::Settings
    # Define your app settings here, for example:
    #
    # setting :my_flag, default: false, constructor: Types::Params::Bool
    setting :database_url, constructor: Types::String
    setting :s3_bucket, constructor: Types::String
    setting :minio_access_key, constructor: Types::String
    setting :minio_secret_key, constructor: Types::String
    setting :minio_region, constructor: Types::String

    setting :redis_url, constructor: Types::String

    # Authentication
    setting :jwt_secret, constructor: Types::String
    setting :access_token_ttl, default: 900, constructor: Types::Params::Integer
    setting :refresh_token_ttl, default: 1_209_600, constructor: Types::Params::Integer
    # SSE ticket: single-use, exchanged for the Bearer token so the long-lived access JWT
    # never has to travel in the /admin/stream query string (see security review 2026-07-12
    # §3.3). Only needs to survive the moment between minting and opening the EventSource.
    setting :stream_ticket_ttl, default: 30, constructor: Types::Params::Integer

    # Observability
    setting :access_log_path,       default: "log/access.json", constructor: Types::String
    setting :access_log_queue_size, default: 4096,              constructor: Types::Params::Integer

    # Scheduling: lab group-split rule
    # Labs with students_now > lab_split_threshold are split into 2 independent sub-groups.
    setting :lab_split_threshold, default: 18,    constructor: Types::Params::Integer
    setting :lab_activity_code,   default: "LAB", constructor: Types::String

    # Phase 2 — media upload pipeline
    setting :media_quarantine_bucket, default: "media-quarantine", constructor: Types::String
    setting :media_clean_bucket,      default: "media-clean",      constructor: Types::String
    setting :media_max_file_size,     default: 52_428_800,         constructor: Types::Params::Integer
  end
end
