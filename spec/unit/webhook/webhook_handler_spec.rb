# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Tinker::Webhook::WebhookHandler do
  describe '#handle' do
    it 'handles JSON string payload' do
      payload = {
        'id' => 'evt_123',
        'type' => 'payment.completed',
        'source' => 'payment',
        'timestamp' => '2024-01-01T00:00:00Z',
        'data' => {
          'id' => '123',
          'status' => 'success',
          'reference' => 'REF-123',
          'amount' => 100.0,
          'currency' => 'KES',
          'channel' => 'mpesa',
          'created_at' => '2024-01-01T00:00:00Z'
        },
        'meta' => { 'app_id' => 'app_123' },
        'security' => { 'signature' => 'sig_123' }
      }.to_json

      handler = Tinker::Webhook::WebhookHandler.new
      event = handler.handle(payload)

      expect(event).to be_a(Tinker::Webhook::WebhookEvent)
      expect(event.payment_event?).to be true
    end

    it 'handles hash payload' do
      payload = {
        'id' => 'evt_123',
        'type' => 'payment.completed',
        'source' => 'payment',
        'timestamp' => '2024-01-01T00:00:00Z',
        'data' => {
          'id' => '123',
          'status' => 'success',
          'reference' => 'REF-123',
          'amount' => 100.0,
          'currency' => 'KES',
          'channel' => 'mpesa',
          'created_at' => '2024-01-01T00:00:00Z'
        },
        'meta' => { 'app_id' => 'app_123' },
        'security' => { 'signature' => 'sig_123' }
      }

      handler = Tinker::Webhook::WebhookHandler.new
      event = handler.handle(payload)

      expect(event).to be_a(Tinker::Webhook::WebhookEvent)
    end

    it 'raises error for invalid JSON' do
      handler = Tinker::Webhook::WebhookHandler.new

      expect { handler.handle('invalid json') }.to raise_error(Tinker::Exception::InvalidPayloadException)
    end

    it 'raises error for non-hash payload' do
      handler = Tinker::Webhook::WebhookHandler.new

      expect { handler.handle('[]') }.to raise_error(Tinker::Exception::InvalidPayloadException)
    end
  end

  describe '#handle_as_transaction' do
    it 'converts payment event to transaction' do
      payload = {
        'id' => 'evt_123',
        'type' => 'payment.completed',
        'source' => 'payment',
        'timestamp' => '2024-01-01T00:00:00Z',
        'data' => {
          'id' => '123',
          'status' => 'success',
          'reference' => 'REF-123',
          'amount' => 100.0,
          'currency' => 'KES',
          'channel' => 'mpesa',
          'created_at' => '2024-01-01T00:00:00Z'
        },
        'meta' => { 'app_id' => 'app_123' },
        'security' => { 'signature' => 'sig_123' }
      }

      handler = Tinker::Webhook::WebhookHandler.new
      transaction = handler.handle_as_transaction(payload)

      expect(transaction).to be_a(Tinker::Model::Transaction)
      expect(transaction.successful?).to be true
    end

    it 'returns nil for non-payment events' do
      payload = {
        'id' => 'evt_123',
        'type' => 'subscription.created',
        'source' => 'subscription',
        'timestamp' => '2024-01-01T00:00:00Z',
        'data' => {
          'id' => '123',
          'status' => 'active'
        },
        'meta' => { 'app_id' => 'app_123' },
        'security' => { 'signature' => 'sig_123' }
      }

      handler = Tinker::Webhook::WebhookHandler.new
      transaction = handler.handle_as_transaction(payload)

      expect(transaction).to be_nil
    end
  end

  describe 'dispute and managed payment events' do
    let(:handler) { described_class.new }

    def event(type, source, data)
      handler.handle({ 'id' => 'e', 'type' => type, 'source' => source, 'timestamp' => 't', 'data' => data })
    end

    it 'parses both dispute payload shapes' do
      opened = event('dispute.opened', 'dispute', 'dispute_case_id' => 'd1', 'normalized_case_status' => 'open',
                                                  'deadline_at' => nil, 'amount_minor' => 5000, 'amount_exponent' => 2,
                                                  'currency' => 'KES')
      expect(opened.dispute_event?).to be true
      expect([opened.dispute_data.dispute_case_id, opened.dispute_data.amount_minor, opened.dispute_data.deadline_at])
        .to eq(['d1', 5000, nil])
      expect(opened.dispute_data.amount_exponent).to eq(2)
      pending = event('dispute.accept_pending', 'dispute', 'dispute_case_id' => 'd1', 'submission_id' => 's1',
                                                           'submission_status' => 'pending')
      expect([pending.dispute_data.submission_id, pending.dispute_data.amount_minor]).to eq(['s1', nil])
    end

    it 'keeps refund and managed payment fields' do
      refunded = event('payment.refunded', 'payment', 'id' => 'p', 'refunded_amount' => 40, 'refund' => { 'id' => 'r1' }).payment_data
      expect([refunded.refunded_amount, refunded.refund['id']]).to eq([40.0, 'r1'])
      managed = event('payment.updated', 'payment', 'payment_id' => 'p9', 'subscription_id' => 's1',
                                                    'external_customer_id' => 'c1').payment_data
      expect([managed.id, managed.subscription_id, managed.external_customer_id]).to eq(%w[p9 s1 c1])
    end
  end
end
