# A cable insert failure raises on the request that saved the change.
# The background writer would swallow that failure and drop the refresh.
module SolidCable
  class BatchedBroadcaster
    def broadcast(channel, payload)
      SolidCable::Message.broadcast(channel, payload)
      track_writes(1) if SolidCable.autotrim?
    end
  end
end
