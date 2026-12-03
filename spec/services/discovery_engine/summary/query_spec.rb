RSpec.describe DiscoveryEngine::Summary::Query do
  subject(:query) { described_class.new("Can I apply?") }

  let(:service) { instance_double(Google::Cloud::DiscoveryEngine::V1::SearchService::Client) }
  let(:response) do
    Google::Cloud::DiscoveryEngine::V1::SearchResponse.new(
      results: [
        { document: { name: "Apply for a driving licence" } },
        { document: {} },
      ],
      summary: {
        summary_text: "You can apply [1] for a driving licence in the UK at the post office [3].",
        summary_with_metadata: {
          citation_metadata: {
            citations: [
              {
                sources: [
                  {
                    reference_index: 0,
                  },
                ],
              },
              {
                sources: [
                  {
                    reference_index: 2,
                  },
                ],
              },
            ],
          },
          references: [
            { uri: "https://www.gov.uk/first",
              chunk_contents: [
                {
                  content: "chunk one",
                },
                {
                  content: "chunk two",
                },
              ] },
            {},
            { uri: "https://www.gov.uk/second",
              chunk_contents: [
                {
                  content: "chunk three",
                },
                {
                  content: "chunk four",
                },
              ] },
            { uri: "https://www.gov.uk/first",
              chunk_contents: [
                {
                  content: "chunk five",
                },
                {
                  content: "chunk six",
                },
              ] },
          ],
        },
      },
    )
  end
  let(:empty_response) { Google::Cloud::DiscoveryEngine::V1::SearchResponse.new }

  before do
    allow(DiscoveryEngine::Clients).to receive(:search_service).and_return(service)
    allow(service).to receive(:search).and_return(double(response:))
  end

  describe "#response" do
    it "queries the default serving config and returns the response" do
      expect(query.response).to equal(response)

      expect(service).to have_received(:search).with(
        {
          page_size: DiscoveryEngine::Summary::Query::NUMBER_OF_RESULTS,
          serving_config: ServingConfig.default.name,
          query: "Can I apply?",
          content_search_spec: {
            summary_spec: { summary_result_count: DiscoveryEngine::Summary::Query::NUMBER_OF_RESULTS,
                            include_citations: true,
                            use_semantic_chunks: true },
          },
        },
        timeout: 60,
      )
    end
  end

  describe "#summary_text" do
    it "returns the summary text" do
      expect(query.summary_text).to eq("You can apply [1] for a driving licence in the UK at the post office [3].")
    end

    it "returns an empty string when there is no summary" do
      allow(service).to receive(:search).and_return(double(response: empty_response))
      expect(query.summary_text).to eq("")
    end
  end

  describe "#citations_with_chunks" do
    it "returns an array of chunks with their citations" do
      result = [
        "[1] chunk one",
        "[1] chunk two",
        "[2] chunk three",
        "[2] chunk four",
        "[3] chunk five",
        "[3] chunk six",
      ]
      expect(query.citations_with_chunks).to eq(result)
    end

    it "returns an empty array when there is no summary" do
      allow(service).to receive(:search).and_return(double(response: empty_response))
      expect(query.citations_with_chunks).to be_empty
    end
  end

  describe "#citations" do
    it "returns nonblank URLs in reference order" do
      expect(query.citations).to eq(["[1] https://www.gov.uk/first", "[2] https://www.gov.uk/second", "[3] https://www.gov.uk/first"])
    end

    it "returns an empty array when there is no summary" do
      allow(service).to receive(:search).and_return(double(response: empty_response))
      expect(query.citations).to be_empty
    end
  end

  describe "#cited_chunks" do
    it "returns only cited chunks" do
      result = [
        "[1] chunk one",
        "[1] chunk two",
        "[3] chunk five",
        "[3] chunk six",
      ]
      expect(query.cited_chunks).to eq(result)
    end
  end
end
