# frozen_string_literal: true

module Tinker
  module Exception
    class AuthenticationException < NetworkException
      def initialize(message, code = ExceptionCode::AUTHENTICATION_ERROR, previous = nil, http_status: nil,
                     error_code: nil)
        super(message, code, previous, http_status: http_status)
        @error_code = error_code
      end

      attr_reader :error_code
    end
  end
end
