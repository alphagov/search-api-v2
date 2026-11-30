module DiscoveryEngine::Summary
  class Query
    NUMBER_OF_RESULTS = 5
    def initialize(question)
      @question = question
    end

    def response
      @response ||= DiscoveryEngine::Clients.search_service.search(
        {
          serving_config: ServingConfig.default.name,
          query: question,
          page_size: NUMBER_OF_RESULTS,
          content_search_spec: {
            summary_spec: { summary_result_count: NUMBER_OF_RESULTS,
                            include_citations: true,
                            use_semantic_chunks: true },
          },
        },
        timeout: 60,
      ).response
    end

    def summary_text
      response.summary&.summary_text.to_s
    end

    def chunks
      chunk_contents.map(&:content)
    end

    def citations
      return [] unless references

      references
        .reject { |reference| reference.uri.blank? }
        .map.with_index(1) { |reference, index| "[#{index}] #{reference.uri.presence}" }
    end

  private

    attr_reader :question

    def references
      summary_with_metadata = response.summary&.summary_with_metadata
      summary_with_metadata&.references
    end

    def chunk_contents
      references.nil? ? [] : references.flat_map { |reference| reference&.chunk_contents }
    end
  end
end
