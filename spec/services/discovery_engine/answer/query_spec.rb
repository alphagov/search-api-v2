RSpec.describe DiscoveryEngine::Answer::Query do
  subject(:query) { described_class.new("my question") }

  let(:service) { instance_double(Google::Cloud::DiscoveryEngine::V1::ConversationalSearchService::Client) }
  let(:response) do
    Google::Cloud::DiscoveryEngine::V1::AnswerQueryResponse.new(
      answer: {
        answer_text: "You can stay forever.",
        citations: [
          { "end_index": 21, sources: [{ reference_id: "0" }, { reference_id: "1" }] },
          { "end_index": 3, sources: [{ reference_id: "0" }] },
        ],
        references: [
          { chunk_info: { content: "A chunk", document_metadata: { uri: "https://www.gov.uk/a" } } },
          { unstructured_document_info: { chunk_contents: [{ content: "Chunk B" }], title: "B" } },
          { chunk_info: { content: "Another chunk", document_metadata: { uri: "https://www.gov.uk/uncited" } } },
        ],
      },
    )
  end

  before do
    allow(DiscoveryEngine::Clients).to receive(:conversational_search_service).and_return(service)
    allow(service).to receive(:answer_query).and_return(response)
  end

  describe "#response" do
    it "queries the default serving config and returns the response" do
      expect(query.response).to eq(response)

      expect(service).to have_received(:answer_query).with(
        serving_config: ServingConfig.default.name,
        query: { text: "my question" },
        answer_generation_spec: { include_citations: true },
      )
    end
  end

  describe "#answer_text" do
    it "returns the answer text with citations" do
      expect(query.answer_text).to eq("You [0] can stay forever. [0, 1]")
    end

    it "returns an empty string when there is no answer" do
      allow(service).to receive(:answer_query).and_return(Google::Cloud::DiscoveryEngine::V1::AnswerQueryResponse.new)
      expect(query.answer_text).to eq("")
    end
  end

  describe "#chunks" do
    it "returns unique list of chunked content of cited references only" do
      expect(query.chunks).to eq(["[0] A chunk", "[1] Chunk B"])
    end

    it "returns an empty array when there is no answer" do
      allow(service).to receive(:answer_query).and_return(Google::Cloud::DiscoveryEngine::V1::AnswerQueryResponse.new)
      expect(query.chunks).to eq([])
    end
  end

  describe "#citations" do
    it "returns unique locations of cited references only" do
      expect(query.citations).to eq(["[0] https://www.gov.uk/a", "[1] B"])
    end

    it "returns an empty array when there is no answer" do
      allow(service).to receive(:answer_query).and_return(Google::Cloud::DiscoveryEngine::V1::AnswerQueryResponse.new)
      expect(query.citations).to eq([])
    end
  end
end
