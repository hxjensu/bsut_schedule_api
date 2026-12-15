# frozen_string_literal: true

require "api_geteway/media/retryable_sanitization_error"

module APIGeteway
  module Media
    # Runs an external command in its own **process group** with a hard
    # wall-clock timeout.  On expiry the entire process group receives SIGTERM
    # (graceful shutdown) followed by SIGKILL after a 3-second grace period,
    # preventing zombie children from holding temp-file handles or accumulating
    # CPU via runaway subprocess trees (e.g. a Ghostscript child that forks).
    #
    # Returns [stdout, stderr, Process::Status].
    # Raises RetryableSanitizationError on timeout.
    # Raises Errno::ENOENT when the binary is not found — callers should
    # rescue this and surface a user-visible "tool not installed" message.
    module Subprocess
      # Default timeout in seconds; override per-call or globally via env.
      DEFAULT_TIMEOUT = ENV.fetch("MEDIA_SANITIZE_TIMEOUT", "30").to_i

      # @param argv    [Array<String>] command + arguments (no shell expansion)
      # @param timeout [Integer]       wall-clock seconds before killing the tree
      # @return [Array(String, String, Process::Status)]
      def self.run(*argv, timeout: DEFAULT_TIMEOUT)
        out_r, out_w = IO.pipe
        err_r, err_w = IO.pipe

        pid = Process.spawn(
          *argv,
          pgroup: true,     # own OS process group — lets us kill the whole tree
          out:    out_w,
          err:    err_w,
          in:     File::NULL
        )
        out_w.close
        err_w.close

        timed_out = false
        pgid      = Process.getpgid(pid)

        timer = Thread.new do
          sleep timeout
          timed_out = true
          begin
            Process.kill("-TERM", pgid)
            sleep 3
            Process.kill("-KILL", pgid)
          rescue Errno::ESRCH
            nil  # process group already gone — benign
          end
        end

        stdout = out_r.read
        stderr = err_r.read
        _, status = Process.waitpid2(pid)

        timer.kill
        timer.join

        out_r.close
        err_r.close

        if timed_out
          raise APIGeteway::Media::RetryableSanitizationError,
                "Subprocess timed out after #{timeout}s: #{File.basename(argv.first.to_s)}"
        end

        [stdout, stderr, status]
      end
    end
  end
end
