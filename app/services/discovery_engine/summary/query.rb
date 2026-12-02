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

    def cited_chunks
      citations_with_chunks(cited_only: true)
    end

    def citations_with_chunks(cited_only: false)
      return [] unless references

      references
        .reject { |reference| reference.uri.blank? || reference.chunk_contents.empty? }
        .flat_map.with_index do |reference, index|
        reference.chunk_contents.filter_map do |chunk|
          content = chunk.content
          if cited_only && !cited_reference?(index)
            next
          end

          next if content.empty?

          "[#{index + 1}] #{content}"
        end
      end
    end

    def citations
      return [] unless references

      references
        .reject { |reference| reference.uri.blank? }
        .map.with_index { |reference, index| "[#{index + 1}] #{reference.uri.presence}" }
    end

  private

    attr_reader :question

    def references
      summary_with_metadata = response.summary&.summary_with_metadata
      summary_with_metadata&.references
    end

    def raw_citations
      summary_with_metadata = response.summary&.summary_with_metadata
      citation_metadata = summary_with_metadata&.citation_metadata
      citation_metadata&.citations
    end

    def cited_reference_indices
      raw_citations.flat_map do |c|
        c.sources.map(&:reference_index)
      end
    end

    def cited_reference?(index)
      cited_reference_indices.include?(index)
    end
  end
end
