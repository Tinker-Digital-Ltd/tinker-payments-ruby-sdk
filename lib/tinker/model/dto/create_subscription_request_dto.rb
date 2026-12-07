# frozen_string_literal: true

module Tinker
  module Model
    module Dto
      class CreateSubscriptionRequestDto
        def initialize(plan_id:, gateway:, customer:, payment_method_id: nil, billing_period: nil, country: nil,
                       return_url: nil)
          @plan_id = plan_id
          @gateway = gateway
          @customer = customer
          @payment_method_id = payment_method_id
          @billing_period = billing_period
          @country = country
          @return_url = return_url
        end

        def to_hash
          payload = {
            plan_id: @plan_id,
            gateway: @gateway,
            customer: @customer.to_hash
          }
          payload[:payment_method_id] = @payment_method_id if @payment_method_id
          payload[:billing_period] = @billing_period if @billing_period
          payload[:country] = @country if @country
          payload[:return_url] = @return_url if @return_url
          payload
        end
      end
    end
  end
end
