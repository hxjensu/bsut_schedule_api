# frozen_string_literal: true

source "https://rubygems.org"

gem "hanami", "~> 2.3.0"
gem "hanami-assets", "~> 3.0.0"
gem "hanami-controller", "~> 2.3.0"
gem "hanami-db", "~> 2.3.0"
gem "hanami-router", "~> 2.3.0"
gem "hanami-validations", "~> 2.3.0"
gem "hanami-view", "~> 2.3.0"

gem "dry-types", "~> 1.7"
gem "dry-operation", ">= 1.0.1"
gem "puma"
gem "rake"
gem "json", "~> 2.19", ">= 2.19.9"

group :development do
  gem "hanami-webconsole", "~> 2.3.0"
end

group :development, :test do
  gem "dotenv"
end

group :cli, :development do
  gem "hanami-reloader", "~> 2.3.0"
end

group :cli, :development, :test do
  gem "hanami-rspec", "~> 2.3.0"
end

group :test do
  # Database
  gem "database_cleaner-sequel"

  # Web integration
  gem "capybara"
  gem "rack-test"
end

gem "rom-sql", "~> 3.7"

gem "pg", "~> 1.6"

gem "aws-sdk-s3", "~> 1.213"

gem "rack", "~> 3.2"

gem "shrine", "~> 3.6"

gem "sequel", "~> 5.101"

gem "hanami-model", "~> 0.0.0"

gem "redis", "~> 5.4"

# Security middleware
gem "rack-cors", "~> 2.0"
gem "rack-attack", "~> 6.7"

gem "jsonapi-serializer", "~> 2.2"

# Authentication & authorization
gem "bcrypt", "~> 3.1"
gem "jwt", "~> 2.9"

# Phase 2 — secure media upload pipeline
gem "marcel",        "~> 1.0"   # magic-byte MIME detection (replaces client-declared type)
gem "ruby-vips",     "~> 2.2"   # image re-encode + EXIF strip (libvips binding)
gem "mini_exiftool", "~> 2.11"  # exiftool wrapper for DOCX/DOC metadata strip
gem "clamby",        "~> 1.4"   # ClamAV wrapper for virus scanning
gem "async",         "~> 2.21"  # fiber scheduler — BackgroundDispatcher Phase-2 runtime
gem "avro",          "~> 1.12"  # Apache Avro — typed cross-service message encoding (Phase 4)
