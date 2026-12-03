require "csv"
require "stringio"

RSpec.describe DiscoveryEngine::Answer::CsvExport do
  subject(:exporter) { described_class.new(logger:) }

  let(:logger) { StringIO.new }
  let(:query) { instance_double(DiscoveryEngine::Answer::Query) }
  let(:temp_dir) { Dir.mktmpdir }
  let(:input_path) { File.join(temp_dir, "input.csv") }
  let(:output_path) { File.join(temp_dir, "output.csv") }

  after do
    FileUtils.remove_entry(temp_dir)
  end

  before do
    allow(DiscoveryEngine::Answer::Query).to receive(:new).and_return(query)
    allow(query).to receive_messages(
      answer_text: "An answer",
      citations: ["https://www.gov.uk/a", "https://www.gov.uk/b"],
      chunks: ["First chunk", "Second chunk"],
    )
  end

  def export(csv_content)
    File.binwrite(input_path, csv_content)
    exporter.export(input_path, output_path)
    CSV.read(output_path, headers: true)
  end

  it "reads Windows-1252 encoded CSV files" do
    rows = export("question_id,question\n1,What’s the cost of a passport?\n".encode("Windows-1252"))

    expect(rows.first["question"]).to eq("What’s the cost of a passport?")
  end

  it "exports questions, answers, chunks and citations" do
    rows = export("question_id,question\n1,Q1\n2,Q2\n")

    expect(rows.headers).to eq(%w[question_id question answer chunks citations])
    expect(rows.map(&:to_h)).to eq([
      {
        "question_id" => "1",
        "question" => "Q1",
        "answer" => "An answer",
        "chunks" => "First chunk\n\nSecond chunk",
        "citations" => "https://www.gov.uk/a\nhttps://www.gov.uk/b",
      },
      {
        "question_id" => "2",
        "question" => "Q2",
        "answer" => "An answer",
        "chunks" => "First chunk\n\nSecond chunk",
        "citations" => "https://www.gov.uk/a\nhttps://www.gov.uk/b",
      },
    ])
  end

  it "raises when a question is missing" do
    expect { export("question_id,question\n1,\n") }
      .to raise_error(RuntimeError, "Missing question in CSV data row 1")
  end

  it "raises when a question ID is missing" do
    expect { export("question_id,question\n,Q1\n") }
      .to raise_error(RuntimeError, "Missing question_id in CSV data row 1")
  end

  it "logs and re-raises errors from answer generation" do
    allow(query).to receive(:answer_text).and_raise(StandardError, "boom")

    expect { export("question_id,question\n1,Q1\n") }
      .to raise_error(StandardError, "boom")

    expect(logger.string).to include("Failed for 1: Q1: boom")
  end

  it "writes only headers when there are no questions" do
    rows = export("question_id,question\n")

    expect(rows.headers).to eq(%w[question_id question answer chunks citations])
    expect(rows).to be_empty
  end
end
