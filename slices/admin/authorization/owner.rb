# auto_register: false
# frozen_string_literal: true

module Admin
  module Authorization
    # The owning organizational unit of a resource row. A resource may have several owners
    # (e.g. a teacher on two kafedras, or a cross-faculty curriculum stream), in which case
    # a write is permitted if ANY owner falls within the account's scopes.
    Owner = Struct.new(:faculty_id, :kafedra_id, keyword_init: true) do
      def faculty? = !faculty_id.nil?
      def kafedra? = !kafedra_id.nil?
    end
  end
end
