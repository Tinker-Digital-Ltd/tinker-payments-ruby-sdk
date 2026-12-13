# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'server SDK parity' do
  let(:client) do
    Tinker::Payments.new(api_public_key: 'public', api_secret_key: 'secret', base_url: 'https://api.test/v1')
  end
  let(:token) { '{"token":"t","expires_in":3600}' }
  let(:request) do
    Tinker::Model::Dto::InitiatePaymentRequestDto.new(amount: 1, currency: 'KES', merchant_reference: 'm',
                                                      return_url: 'https://e.com')
  end

  def reply(status, body, auth_status: 200, auth_body: token)
    stub_request(:post, 'https://api.test/v1/auth/token').to_return(status: auth_status, body: auth_body)
    stub_request(:any, %r{/merchant/}).to_return(status: status, body: body)
  end

  it 'exposes the operation while an initiation is still processing' do
    reply(202, '{"success":true,"data":{"operation_id":"op1","execution_status":"executing","retry_allowed":false}}')
    result = client.transactions.initiate(request, 'key')
    expect([result.operation_id, result.execution_status, result.initiation_data]).to eq(['op1', 'executing', nil])
  end

  it 'leaves the operation fields empty on a created payment' do
    reply(200, '{"success":true,"data":{"paymentReference":"p","status":"pending"}}')
    result = client.transactions.initiate(request)
    expect([result.operation_id, result.execution_status]).to eq([nil, nil])
  end

  it 'sends the optional list filters' do
    reply(200, '{"success":true,"data":[]}')
    client.subscriptions.list
    client.subscriptions.list(limit: 5, status: 'past_due')
    client.products.list
    client.products.list(limit: 500, type: 'one_time')
    %w[subscriptions subscriptions?limit=5&status=past_due products products?limit=500&type=one_time].each do |path|
      expect(a_request(:get, "https://api.test/v1/merchant/#{path}")).to have_been_made
    end
  end

  it 'grants until revoked when no duration or end time is given' do
    reply(201, '{"success":true,"data":{}}')
    client.customers.grant_promotional_entitlement('c1', 'pro')
    expect(a_request(:post, %r{/promotional}).with(body: '{"lifetime":true}')).to have_been_made
  end

  it 'raises an invalid payload for a non-JSON success response' do
    reply(200, '<html>')
    expect { client.products.list }.to raise_error(Tinker::Exception::InvalidPayloadException)
  end

  it 'accepts an empty success response' do
    reply(204, '')
    expect { client.products.list }.not_to raise_error
  end

  it 'raises an invalid payload for a non-JSON token response' do
    reply(200, '{}', auth_body: '<html>')
    expect { client.products.list }.to raise_error(Tinker::Exception::InvalidPayloadException)
  end

  it 'carries status and error code on token failures' do
    reply(200, '{}', auth_status: 401,
                     auth_body: '{"success":false,"error":{"code":"UNAUTHORIZED","message":"bad"}}')
    expect { client.products.list }.to raise_error(Tinker::Exception::AuthenticationException) { |error|
      expect(error).to be_a(Tinker::Exception::NetworkException)
      expect([error.http_status, error.error_code]).to eq([401, 'UNAUTHORIZED'])
    }
  end

  it 'keeps a non-JSON token error a network error with its status' do
    reply(200, '{}', auth_status: 502, auth_body: '<html>')
    expect { client.products.list }.to raise_error(Tinker::Exception::NetworkException) { |error|
      expect(error.http_status).to eq(502)
    }
  end

  it 'times out every phase of a request after 30 seconds' do
    reply(200, '{}')
    timeouts = []
    allow_any_instance_of(Net::HTTP).to receive(:request).and_wrap_original do |original, *args, &block|
      http = original.receiver
      timeouts << [http.open_timeout, http.read_timeout, http.write_timeout]
      original.call(*args, &block)
    end
    client.products.list
    expect(timeouts.uniq).to eq([[30, 30, 30]])
  end
end
