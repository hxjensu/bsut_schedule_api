# auto_register: false
# frozen_string_literal: true

module Admin
  # Slice-level presenter base.
  # Inherits the full Presenter DSL from APIGeteway::Presenter.
  # Subclasses live under slices/admin/presenters/ and are auto-registered
  # by Hanami as singleton callables, e.g. "presenters.teacher_presenter".
  class Presenter < APIGeteway::Presenter
  end
end
