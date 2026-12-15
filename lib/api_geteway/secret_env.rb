# frozen_string_literal: true

module APIGeteway
  # Resolve mounted secret files before Hanami and its providers read ENV.
  # The file value takes precedence when both NAME and NAME_FILE are present.
  module SecretEnv
    KEYS = %w[
      DATABASE_URL DATABASE_URL_TEST POSTGRES_PASSWORD REDIS_URL JWT_SECRET
      MINIO_ACCESS_KEY MINIO_SECRET_KEY SEED_ADMIN_EMAIL SEED_ADMIN_PASSWORD
      OPS_CONSOLE_PASSWORD
    ].freeze

    module_function

    def load!
      KEYS.each do |key|
        file_key = "#{key}_FILE"
        path = ENV[file_key]
        next if path.nil?
        raise ArgumentError, "#{file_key} must be an absolute path" unless path.start_with?("/")

        stat = File.lstat(path)
        raise ArgumentError, "#{file_key} must refer to a regular non-symlink file" unless stat.file?
        raise ArgumentError, "#{file_key} permissions allow writes by group or others" unless (stat.mode & 0o022).zero?
        raise ArgumentError, "#{file_key} is too large" if stat.size > 65_536

        value = File.binread(path).sub(/\r?\n\z/, "").force_encoding(Encoding::UTF_8)
        raise ArgumentError, "#{file_key} is empty" if value.empty?
        raise ArgumentError, "#{file_key} must contain UTF-8 text" unless value.valid_encoding?
        raise ArgumentError, "#{file_key} contains a NUL byte" if value.include?("\0")

        ENV[key] = value
        ENV.delete(file_key)
      rescue Errno::ENOENT, Errno::EACCES => error
        raise ArgumentError, "Unable to read #{file_key}: #{error.class}"
      end
    end
  end
end
