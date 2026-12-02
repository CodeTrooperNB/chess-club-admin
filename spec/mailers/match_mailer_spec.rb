require "rails_helper"

RSpec.describe "Result mail", type: :mailer do
  include ActiveJob::TestHelper

  fixtures :clubs, :members, :member_data_keys

  before do
    clear_enqueued_jobs
    clear_performed_jobs
    ActionMailer::Base.deliveries.clear
  end

  def record_upset
    Match.record!(
      club: clubs(:netstock),
      first_member: members(:six),
      second_member: members(:one),
      winner: members(:six)
    )
  end

  def result_mail_jobs
    enqueued_jobs.select { |job| job[:job] == ResultMailJob }
  end

  def queued_targets
    result_mail_jobs.map { |job| mail_arguments(job) }
  end

  def mail_arguments(job)
    keyword_args = job.fetch(:args).last
    keyword_args[:args] || keyword_args["args"]
  end

  def queued_payload
    result_mail_jobs.map { |job| job.fetch(:args) }
  end

  it "queues one email per player, with the result and the player, and no address" do
    match = record_upset

    expect(queued_targets).to contain_exactly(
      [ match.id, members(:one).id ],
      [ match.id, members(:six).id ]
    )
    expect(queued_payload.to_json).not_to include("@")
    expect(queued_payload.to_json).not_to include("one@netstockcc.example")
    expect(queued_payload.to_json).not_to include("six@netstockcc.example")
  end

  it "keeps the saved result when the email cannot be queued" do
    allow(MatchMailer).to receive(:rank_change).and_raise(RuntimeError, "mail failed")

    expect {
      record_upset
    }.to raise_error(Match::ResultMailFailed)

    match = Match.order(:id).last
    expect(match).to be_present
    expect(match.first_member_rank_before).to eq(6)
    expect(match.first_member_rank_after).to eq(4)
    expect(match.second_member_rank_before).to eq(1)
    expect(match.second_member_rank_after).to eq(2)
    expect(members(:six).reload.rank).to eq(4)
    expect(members(:one).reload.rank).to eq(2)
  end

  it "still queues both emails when the open board cannot refresh" do
    expect(Turbo::StreamsChannel).to receive(:broadcast_replace_to).at_least(:once).and_raise(IOError, "cable down")

    expect { record_upset }.to raise_error(Club::BoardRefreshFailed)

    expect(Match.count).to eq(1)
    expect(queued_targets).to contain_exactly(
      [ Match.order(:id).last.id, members(:one).id ],
      [ Match.order(:id).last.id, members(:six).id ]
    )
    expect(queued_payload.to_json).not_to include("@")
  end

  it "sends the rank before and after, and skips a player whose email can no longer be read" do
    removed_address = members(:six).email
    match = record_upset
    members(:six).remove!

    expect(queued_payload.to_json).not_to include(removed_address)
    expect(queued_payload.to_json).not_to include("@")

    expect { perform_enqueued_jobs }.not_to raise_error

    expect(ActionMailer::Base.deliveries.map { |mail| mail.to }).to eq([ [ members(:one).email ] ])
    sent = ActionMailer::Base.deliveries.sole
    expect(sent.subject).to eq("Your rank at Netstock Chess Club")
    expect(sent.text_part.body.decoded).to include("1st")
    expect(sent.text_part.body.decoded).to include("2nd")
    expect(sent.text_part.body.decoded).not_to include("@")
    expect(sent.html_part.body.decoded).to include("1st")
    expect(sent.html_part.body.decoded).to include("2nd")
    expect(sent.html_part.body.decoded).not_to include(removed_address)
    expect(Match.find(match.id)).to be_present
  end

  it "tries a failed send again, and the result stays saved" do
    match = record_upset
    allow_any_instance_of(Mail::Message).to receive(:deliver).and_raise(Net::OpenTimeout.new("timed out"))

    expect {
      5.times { perform_enqueued_jobs }
    }.to raise_error(Net::OpenTimeout)

    expect(Match.find(match.id).second_member_rank_after).to eq(2)
    expect(members(:one).reload.rank).to eq(2)
    expect(members(:six).reload.rank).to eq(4)
  end
end
