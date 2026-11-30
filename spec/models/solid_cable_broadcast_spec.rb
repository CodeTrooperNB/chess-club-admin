require "rails_helper"

RSpec.describe SolidCable::BatchedBroadcaster do
  it "inserts the cable message before returning, and an insert failure reaches the caller" do
    messages = Class.new do
      class << self
        attr_reader :calls

        def broadcast(channel, payload)
          @calls = [ channel, payload ]
        end
      end
    end
    stub_const("SolidCable::Message", messages)

    broadcaster = described_class.allocate
    allow(SolidCable).to receive(:autotrim?).and_return(false)
    broadcaster.broadcast("club-stream", "payload")
    expect(messages.calls).to eq([ "club-stream", "payload" ])

    def messages.broadcast(*)
      raise IOError, "cable down"
    end
    expect { broadcaster.broadcast("club-stream", "payload") }.to raise_error(IOError, "cable down")
  end
end
