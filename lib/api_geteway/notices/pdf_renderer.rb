# frozen_string_literal: true

require "cgi"
require "date"
require "tempfile"
require "api_geteway/media/subprocess"

module APIGeteway
  module Notices
    # Renders a local, generated HTML document with WeasyPrint. The container
    # installs DejaVu and the stylesheet declares it explicitly, so Russian text
    # is embedded reliably instead of relying on a browser's host fonts. Ghostscript
    # joins the generated PDFs for a print-ready department batch.
    class PdfRenderer
      PDF_RENDERER_BIN = ENV.fetch("NOTICE_PDF_RENDERER_BIN", "weasyprint")
      GHOSTSCRIPT_BIN = ENV.fetch("GHOSTSCRIPT_BIN", "gs")
      FONT_PATH = ENV.fetch("NOTICE_PDF_FONT_PATH", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf")
      RENDER_TIMEOUT = ENV.fetch("NOTICE_PDF_RENDER_TIMEOUT", "60").to_i

      raise ArgumentError, "NOTICE_PDF_RENDER_TIMEOUT must be positive" unless RENDER_TIMEOUT.positive?

      def render(report)
        with_tempfile("notice", ".html") do |html|
          html.write(html_for(report))
          html.flush
          with_tempfile("notice", ".pdf") do |pdf|
            pdf.close
            run!(PDF_RENDERER_BIN, "--quiet", html.path, pdf.path)
            File.binread(pdf.path)
          end
        end
      end

      def merge(inputs)
        Tempfile.create(["notice-merged", ".pdf"]) do |output|
          output.close
          files = inputs.map do |pdf|
            file = Tempfile.new(["notice-source", ".pdf"])
            file.binmode
            file.write(pdf)
            file.flush
            file.close
            file
          end
          run!(GHOSTSCRIPT_BIN, "-dBATCH", "-dNOPAUSE", "-dSAFER", "-sDEVICE=pdfwrite",
               "-sOutputFile=#{output.path}", *files.map(&:path))
          File.binread(output.path)
        ensure
          files&.each { |file| file.unlink rescue nil }
        end
      end

      private

      def with_tempfile(prefix, suffix)
        Tempfile.create([prefix, suffix]) do |file|
          file.binmode
          yield file
        end
      end

      def run!(*command)
        _stdout, stderr, status = APIGeteway::Media::Subprocess.run(
          *command, timeout: RENDER_TIMEOUT
        )
        return if status.success?

        raise "notice PDF renderer failed (#{status.exitstatus}): #{stderr.to_s.strip.slice(0, 300)}"
      end

      def html_for(report)
        <<~HTML
          <!doctype html><html lang="ru"><head><meta charset="utf-8"><style>
          @font-face { font-family: Notice; src: url('file://#{h(FONT_PATH)}'); }
          @page { size: A4; margin: 12mm 10mm; }
          * { box-sizing: border-box; } body { font-family: Notice, DejaVu Sans, sans-serif; color: #111; font-size: 10pt; }
          h1 { text-align: center; font-size: 15pt; margin: 0 0 8px; } p { margin: 3px 0; }
          table { width: 100%; border-collapse: collapse; margin-top: 12px; } thead { display: table-header-group; }
          th, td { border: 1px solid #333; padding: 4px; vertical-align: top; } th { background: #eee; text-align: left; font-size: 8pt; }
          td { font-size: 8pt; } .muted { color: #555; font-size: 8pt; margin-top: 18px; }
          </style></head><body>
          <h1>ИЗВЕЩЕНИЕ</h1>
          <p><strong>Преподаватель:</strong> #{h(teacher_name(report.teacher))}</p>
          <p><strong>Период:</strong> #{h(report.period_label)}#{h(date_range(report))}</p>
          <p><strong>Семестр:</strong> #{h(semester_label(report))}</p>
          #{table_for(report)}
          <p class="muted">Дата формирования: #{Date.today.strftime("%d.%m.%Y")}</p>
          </body></html>
        HTML
      end

      def table_for(report)
        return "<p>Занятия для выбранного периода не назначены.</p>" if report.rows.empty?

        rows = report.rows.map do |row|
          "<tr><td>#{h(row.date.strftime("%d.%m.%Y"))}<br>#{h(row.weekday)}</td>" \
          "<td>#{h("#{row.call_number}. #{row.time_slot_start_time}–#{row.time_slot_end_time}")}</td>" \
          "<td>#{h(Array(row.groups).join(", "))}</td>" \
          "<td>#{h([row.activity_type_name, row.subject_name].compact.join("\n")).gsub("\n", "<br>")}</td>" \
          "<td>#{h(Array(row.rooms).join(", "))}</td></tr>"
        end.join
        "<table><thead><tr><th>Число</th><th>Часы</th><th>Поток, группа</th><th>Вид занятий</th><th>Аудитория</th></tr></thead><tbody>#{rows}</tbody></table>"
      end

      def teacher_name(teacher)
        [teacher && teacher[:last_name], teacher && teacher[:first_name], teacher && teacher[:middle_name]].compact.join(" ")
      end

      def date_range(report)
        return "" unless report.start_date && report.end_date

        format(", %<start>s–%<finish>s", start: report.start_date.strftime("%d.%m.%Y"), finish: report.end_date.strftime("%d.%m.%Y"))
      end

      def semester_label(report)
        years = [report.semester_start_year, report.semester_end_year].compact.join("/")
        "#{report.semester_number}#{years.empty? ? "" : " (#{years})"}"
      end

      def h(value)
        CGI.escapeHTML(value.to_s)
      end
    end
  end
end
