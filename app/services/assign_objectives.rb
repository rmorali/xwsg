class AssignObjectives
  def reset!
    Objective.update_all(squad_id: nil, completed: false)
  end

  def assign!
    reset!

    categories = Objective.active.distinct.pluck(:category)
    return if categories.empty?

    squads = Squad.all.to_a.shuffle

    categories.each do |category|
      squads.each do |squad|
        chosen = pick_objective_for(squad, category)
        chosen&.update!(squad_id: squad.id, completed: false)
      end
    end
  end

  private

  def pick_objective_for(squad, category)
    pool = Objective.available.where(category: category)

    # Prioriza objetivo exclusivo da facção; se não houver, usa o pool geral (faction_id: nil)
    faction_specific = pool.where(faction_id: squad.faction_id)
    return faction_specific.sample if faction_specific.exists?

    pool.where(faction_id: nil).sample
  end
end