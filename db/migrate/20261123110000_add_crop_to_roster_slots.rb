# The part of a roster slot's uploaded art to show, chosen in the game editor's
# cropper: fractions (0–1) of the original image, so the original is kept and
# can be re-cropped later. All blank = no crop.
class AddCropToRosterSlots < ActiveRecord::Migration[8.1]
  def change
    add_column :roster_slots, :crop_x, :float
    add_column :roster_slots, :crop_y, :float
    add_column :roster_slots, :crop_w, :float
    add_column :roster_slots, :crop_h, :float
  end
end
