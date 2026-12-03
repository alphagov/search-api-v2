module DiscoveryEngine::Answer
  class Query
    def initialize(question)
      @question = question
    end

    def response
      @response ||= DiscoveryEngine::Clients.conversational_search_service.answer_query(
        serving_config: ServingConfig.default.name,
        query: { text: question },
        answer_generation_spec: { include_citations: true },
      )
    end

    def answer_text
      return "" unless response.answer

      add_inline_citations(response.answer&.answer_text.to_s)
    end

    def chunks
      return [] unless response.answer

      references = response.answer.references
      cited_ids = response.answer.citations.flat_map { |c| c.sources.map(&:reference_id) }

      cited_ids.filter_map { |id| "[#{id}] " + reference_chunks(references[id.to_i]) }.uniq
    end

    def citations
      return [] unless response.answer

      references = response.answer.references
      cited_ids = response.answer.citations.flat_map { |c| c.sources.map(&:reference_id) }

      cited_ids.filter_map { |id| "[#{id}] " + reference_location(references[id.to_i]) }.uniq
    end

  private

    attr_reader :question

    def add_inline_citations(answer_text)
      byte_text = answer_text.b # force byte encoding to safely handle UTF-8 byte offsets

      # Sort citations in reverse order by end index so inserting markers doesn't shift offsets of preceding citations
      sorted_citations = response.answer.citations.sort_by { |c| -c.end_index }

      sorted_citations.each do |citation|
        ref_indices = citation.sources.map(&:reference_id)
        next if ref_indices.empty?

        marker = " [#{ref_indices.join(', ')}]"
        byte_text.insert(citation.end_index, marker)
      end

      byte_text.force_encoding("UTF-8")
    end

    def reference_location(reference)
      return unless reference
      return reference.chunk_info.document_metadata&.uri.presence if reference.chunk_info

      document = reference.unstructured_document_info
      return document.uri.presence || document.title.presence if document

      reference.structured_document_info&.uri.presence
    end

    def reference_chunks(reference)
      return unless reference
      return reference.chunk_info.content if reference.chunk_info

      document = reference.unstructured_document_info
      document.chunk_contents.flat_map(&:content).join("\n") if document
    end
  end
end
