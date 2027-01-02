class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true

  def self.reset_pk_sequence!
    if connection.adapter_name.downcase.include?('sqlite')
      connection.execute("DELETE FROM sqlite_sequence WHERE name = '#{table_name}'")
    elsif connection.respond_to?(:reset_pk_sequence!)
      connection.reset_pk_sequence!(table_name)
    end
  end
end
