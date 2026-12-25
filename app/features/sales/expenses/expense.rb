class Expense < ApplicationRecord
  include ExpenseDetails

  validates :spent_on, presence: true
end
