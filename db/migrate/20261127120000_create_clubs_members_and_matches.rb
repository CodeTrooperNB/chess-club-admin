class CreateClubsMembersAndMatches < ActiveRecord::Migration[8.1]
  def change
    create_table :clubs do |t|
      t.string :name, null: false

      t.timestamps
    end

    create_table :members do |t|
      t.references :club, null: false, index: false
      t.string :name, null: false
      t.string :surname, null: false
      t.integer :rank
      t.integer :games_played, null: false, default: 0
      t.datetime :removed_at

      t.timestamps
    end

    add_index :members, [ :club_id, :rank ], unique: true
    add_foreign_key :members, :clubs

    create_table :matches do |t|
      t.references :club, null: false, foreign_key: true
      t.references :first_member, null: false, foreign_key: { to_table: :members }
      t.references :second_member, null: false, foreign_key: { to_table: :members }
      t.references :winner, foreign_key: { to_table: :members }
      t.integer :first_member_rank_before, null: false
      t.integer :first_member_rank_after, null: false
      t.integer :second_member_rank_before, null: false
      t.integer :second_member_rank_after, null: false

      t.timestamps
    end
  end
end
