# frozen_string_literal: true

module Tinker
  module Webhook
    module Dto
      class PaymentEventDataDto
        attr_reader :id, :status, :reference, :amount, :currency, :channel, :created_at, :paid_at, :country,
                    :refunded_amount, :refund, :subscription_id, :external_customer_id

        def initialize(data)
          @id = data['id'] || data['payment_id']
          @status = Tinker::Enum::PaymentStatus.parse(data['status'])
          @reference = data['reference']
          @amount = data['amount'].to_f
          @currency = data['currency']
          @channel = data['channel']
          @created_at = data['created_at']
          @paid_at = data['paid_at']
          @country = data['country']
          @refunded_amount = data['refunded_amount'].is_a?(Numeric) ? data['refunded_amount'].to_f : nil
          @refund = data['refund'].is_a?(Hash) ? data['refund'] : nil
          @subscription_id = data['subscription_id']
          @external_customer_id = data['external_customer_id']
        end

        def to_hash
          {
            'id' => @id,
            'status' => @status.to_s,
            'reference' => @reference,
            'amount' => @amount,
            'currency' => @currency,
            'channel' => @channel,
            'created_at' => @created_at,
            'paid_at' => @paid_at
          }.merge(optional_hash)
        end

        private

        def optional_hash
          {
            'country' => @country, 'refunded_amount' => @refunded_amount, 'refund' => @refund,
            'subscription_id' => @subscription_id, 'external_customer_id' => @external_customer_id
          }.compact
        end
      end
    end
  end
end
