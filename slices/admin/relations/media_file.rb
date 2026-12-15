# frozen_string_literal: true

module Admin
  module Relations
    class MediaFile < Admin::DB::Relation
      schema :media_files, infer: true
    end
  end
end
