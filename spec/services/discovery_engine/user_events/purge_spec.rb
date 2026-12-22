RSpec.describe DiscoveryEngine::UserEvents::Purge do
  subject(:purge_events) { described_class.new(from:, to:) }

  let(:from) { Date.new(2000, 1, 1) }
  let(:to) { Date.new(2000, 1, 30) }
  let(:client) do
    instance_double(
      ::Google::Cloud::DiscoveryEngine::V1::UserEventService::Client,
      purge_user_events: operation,
    )
  end
  let(:result) { Google::Cloud::DiscoveryEngine::V1::PurgeUserEventsResponse.new(purge_count: 42) }
  let(:operation) do
    instance_double(Gapic::Operation, done?: true, error?: false, results: result)
  end

  before do
    allow(operation).to receive(:wait_until_done!).and_yield(operation)
    allow(DiscoveryEngine::Clients).to receive(:user_event_service).and_return(client)
  end

  around do |example|
    Timecop.freeze(Time.zone.local(1989, 12, 13, 1, 2, 3)) do
      example.call
    end
  end

  describe ".purge_final_week_of_retention_period" do
    let(:purge) { instance_double(described_class, call: nil) }

    before do
      allow(described_class).to receive(:new).and_return(purge)

      described_class.purge_final_week_of_retention_period
    end

    it "purges one week's worth of user events from the final day of the retention period" do
      expect(described_class).to have_received(:new).with(
        from: Date.new(1987, 12, 13),
        to: Date.new(1987, 12, 20),
      )
    end
  end

  describe "#call" do
    let(:log) { StringIO.new }

    before do
      allow(Rails).to receive(:logger).and_return(ActiveSupport::Logger.new(log))
    end

    it "purges user events within the specified date range" do
      purge_events.call

      expect(client).to have_received(:purge_user_events).with(
        parent: DataStore.default.name,
        filter: 'eventTime > "2000-01-01T00:00:00Z" eventTime < "2000-01-31T00:00:00Z"',
        force: true,
      )
    end

    it "allows up to two hours for the purge to finish" do
      purge_events.call

      expect(operation).to have_received(:wait_until_done!).with(retry_policy: { timeout: 7200 })
    end

    it "logs the purge count" do
      purge_events.call

      expect(log.string).to include("Successfully purged 42 user events")
    end

    it "logs a zero count as a successful purge" do
      result.purge_count = 0
      purge_events.call

      expect(log.string).to include("Successfully purged 0 user events")
    end

    it "warns when the completed operation has no result" do
      allow(operation).to receive(:results).and_return(nil)
      purge_events.call

      expect(log.string).to include("purge_user_events completed without a result")
    end

    it "raises the original upstream error message" do
      error = Google::Rpc::Status.new(code: 7, message: "Permission denied")
      allow(operation).to receive_messages(error?: true, results: error)

      expect { purge_events.call }.to raise_error(RuntimeError, "Permission denied")
    end

    it "raises if polling stops before the operation completes" do
      allow(operation).to receive_messages(done?: false, results: nil)

      expect { purge_events.call }.to raise_error(RuntimeError, "Stopped waiting for purge_user_events before it completed")
    end
  end

  context "with an excessively long date range" do
    let(:from) { Date.new(2000, 1, 1) }
    let(:to) { Date.new(2000, 2, 1) }

    it "raises an error" do
      expect { purge_events.call }.to raise_error(ArgumentError, /date range is too long/)
    end
  end

  context "with an inverted date range" do
    let(:from) { Date.new(2000, 1, 31) }
    let(:to) { Date.new(2000, 1, 1) }

    it "raises an error" do
      expect { purge_events.call }.to raise_error(ArgumentError, /from date is after to date/)
    end
  end
end
