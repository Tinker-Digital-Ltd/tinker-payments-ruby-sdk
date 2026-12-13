# frozen_string_literal: true

module Tinker
  module Exception
    class NetworkException < StandardError
      def initialize(message, code = ExceptionCode::NETWORK_ERROR, previous = nil, http_status: nil)
        super(message)
        @code = code
        @http_status = http_status
        set_backtrace(previous.backtrace) if previous
      end

      attr_reader :code, :http_status
    end
  end
end
