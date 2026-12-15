# frozen_string_literal: true

module Admin
  module Relations
    class AssignmentRoomReferences < Admin::DB::Relation
      schema :assignment_room_references, infer: true do 
        associations do 
          belongs_to :teaching_assignment
          belongs_to :room
        end
      end
      use :pagination
      per_page 20
    end
  end
end
