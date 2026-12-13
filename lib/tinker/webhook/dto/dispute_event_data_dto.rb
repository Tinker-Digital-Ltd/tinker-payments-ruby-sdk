# frozen_string_literal: true

module Tinker
  module Webhook
    module Dto
      class DisputeEventDataDto
        attr_reader :dispute_case_id, :normalized_case_status, :occurred_at, :deadline_at, :amount_minor,
                    :amount_exponent, :currency, :submission_id, :submission_type, :submission_status

        def initialize(data)
          @dispute_case_id = data['dispute_case_id'].to_s
          @normalized_case_status = data['normalized_case_status'].to_s
          @occurred_at = data['occurred_at']
          @deadline_at = data['deadline_at']
          @amount_minor = data['amount_minor'].is_a?(Numeric) ? data['amount_minor'].to_i : nil
          @amount_exponent = data['amount_exponent'].is_a?(Numeric) ? data['amount_exponent'].to_i : nil
          @currency = data['currency']
          @submission_id = data['submission_id']
          @submission_type = data['submission_type']
          @submission_status = data['submission_status']
        end

        def to_hash
          {
            'dispute_case_id' => @dispute_case_id, 'normalized_case_status' => @normalized_case_status,
            'occurred_at' => @occurred_at, 'deadline_at' => @deadline_at, 'amount_minor' => @amount_minor,
            'amount_exponent' => @amount_exponent,
            'currency' => @currency, 'submission_id' => @submission_id, 'submission_type' => @submission_type,
            'submission_status' => @submission_status
          }
        end
      end
    end
  end
end
