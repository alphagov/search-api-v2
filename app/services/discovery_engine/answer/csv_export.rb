require "csv"

module DiscoveryEngine::Answer
  class CsvExport
    HEADERS = %w[question_id question answer chunks citations].freeze

    def initialize(logger: $stderr)
      @logger = logger
    end

    def export(input_path, output_path)
      CSV.open(output_path, "w") do |out|
        out << HEADERS
        encoding = File.binread(input_path).force_encoding("UTF-8").valid_encoding? ? "bom|utf-8" : "Windows-1252:UTF-8"

        CSV.foreach(input_path, headers: true, header_converters: :downcase, encoding:).with_index(1) do |row, index|
          question_id = row["question_id"]
          question = row["question"]

          raise "Missing question_id in CSV data row #{index}" if question_id.blank?
          raise "Missing question in CSV data row #{index}" if question.blank?

          logger.puts("Processing question_id: #{question_id}, question: #{question}")
          out << answer_row(question_id, question)
        end
      end
    end

  private

    attr_reader :logger

    def answer_row(question_id, question)
      query = Query.new(question)
      [question_id, question, query.answer_text, query.chunks.join("\n\n"), query.citations.join("\n")]
    rescue StandardError => e
      logger.puts("Failed for #{question_id}: #{question}: #{e.message}")
      raise
    end
  end
end
