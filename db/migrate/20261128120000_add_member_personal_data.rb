class AddMemberPersonalData < ActiveRecord::Migration[8.1]
  def change
    reversible do |dir|
      dir.up { Member::Cipher.application_key }
    end

    add_column :members, :email_ciphertext, :binary
    add_column :members, :birthday_ciphertext, :binary
    add_column :members, :email_bindex, :binary, limit: 32

    create_table :member_data_keys do |t|
      t.references :member, null: false, foreign_key: true, index: { unique: true }
      t.binary :wrapped_key, null: false

      t.timestamps
    end

    reversible do |dir|
      dir.up { backfill_existing_members }
    end

    change_column_null :members, :email_ciphertext, false
    change_column_null :members, :birthday_ciphertext, false
    add_index :members, [ :club_id, :email_bindex ], unique: true
  end

  private
    # Rows already stored have no email. A placeholder lets the ciphertext columns become required.
    def backfill_existing_members
      Member.reset_column_information
      MemberDataKey.reset_column_information

      now = Time.current
      Member.find_each do |member|
        email = "member-#{member.id}@example.invalid"
        data_key = Member::Cipher.generate_data_key
        member.update_columns(
          email_ciphertext: Member::Cipher.encrypt(data_key, email),
          birthday_ciphertext: Member::Cipher.encrypt(data_key, "1970-01-01"),
          email_bindex: Member::Cipher.blind_index(email)
        )
        MemberDataKey.insert_all!([ {
          member_id: member.id,
          wrapped_key: Member::Cipher.wrap(data_key),
          created_at: now,
          updated_at: now
        } ])
      end
    end
end
