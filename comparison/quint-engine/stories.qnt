module dropTeamLock1 {
  import engine.* from "./engine"
  import model.* from "./model"
  import interleave(VERSION = 1, HALFWAY = 1).* from "./interleave"

  run theStoryBloodToldTest =
    initWith(Map(Team -> Some(TeamRow), Membership(Ann) -> None, Membership(Bob) -> Some(Admin), Membership(Cy) -> Some(Admin)))
      .then(startWith(Leave(Bob)))
      .then(resumeWith(0))
      .then(resumeWith(0))
      .then(resumeWith(0))
      .expect(kept)
      .then(visitWith(Leave(Cy)))
      .expect(kept)
      .then(resumeWith(0))
      .expect(not(kept))
}

module dropRecount0 {
  import engine.* from "./engine"
  import model.* from "./model"
  import interleave(VERSION = 2, HALFWAY = 0).* from "./interleave"

  run theStoryBloodToldTest =
    initWith(Map(Team -> Some(TeamRow), Membership(Ann) -> None, Membership(Bob) -> None, Membership(Cy) -> Some(Admin)))
      .expect(kept)
      .then(visitWith(Leave(Cy)))
      .expect(not(kept))
}

module lockAdminRows2 {
  import engine.* from "./engine"
  import model.* from "./model"
  import interleave(VERSION = 3, HALFWAY = 2).* from "./interleave"

  run theStoryBloodToldTest =
    initWith(Map(Team -> Some(TeamRow), Membership(Ann) -> Some(Member), Membership(Bob) -> Some(Member), Membership(Cy) -> Some(Admin)))
      .then(startWith(Leave(Ann)))
      .then(startWith(Leave(Bob)))
      .then(resumeWith(0))
      .then(visitWith(Promote(Bob)))
      .then(visitWith(Leave(Cy)))
      .then(resumeWith(0))
      .then(resumeWith(0))
      .then(resumeWith(1))
      .then(visitWith(Promote(Ann)))
      .then(resumeWith(0))
      .then(resumeWith(0))
      .then(resumeWith(1))
      .then(resumeWith(1))
      .then(resumeWith(1))
      .expect(kept)
      .then(resumeWith(0))
      .expect(kept)
      .then(resumeWith(1))
      .expect(not(kept))
}
