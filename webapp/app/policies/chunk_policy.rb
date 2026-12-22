# frozen_string_literal: true

# Lets anyone who has logged in read restricted chunks. See Searchlight::ChunkPolicy.
class ChunkPolicy
  def initialize(authenticated:)
    @authenticated = authenticated
  end

  def view_restricted?
    @authenticated
  end
end
