/// A meeting for tests and pictures. It is not part of the app.
extension Meeting {
    static var sample: Meeting { Meeting(rows: [
        Speech(start: 1000, end: 6000, speaker: "s1", text: L("오늘은 전시회 첫날에 누가 어떤 일을 맡을지 정하면 좋겠어요.", "Today let's decide who does what on the first day of the exhibition.")),
        Speech(start: 7200, end: 12700, speaker: "s2", text: L("입구 안내는 제가 할게요. 오시는 분들 이름표도 미리 준비해 둘게요.", "I'll greet people at the entrance. I'll get the name tags ready too.")),
        Speech(start: 13100, end: 16300, speaker: "s3", text: L("포스터는 어디에 붙일까요? 엘리베이터 옆은 어때요?", "Where should the posters go? How about next to the elevator?")),
        Speech(start: 16500, end: 21900, speaker: "s1", text: L("좋아요. 입구에서 바로 보이는 쪽에도 한 장 더 붙여 주세요.", "Sounds good. Please put one more where people see it from the entrance.")),
        Speech(start: 21500, end: 24800, speaker: "s3", text: L("네, 그럼 두 장 인쇄해 갈게요.", "Okay, I'll print two and bring them."), overlap: true),
        Speech(start: 25000, end: 29200, speaker: "s2", text: L("저희는 당일에 몇 시까지 모이면 될까요?", "What time should we all be there that day?")),
        Speech(start: 29700, end: 33200, speaker: "s1", text: L("아홉 시에 입구에서 만나요. 같이 한 바퀴 돌아보죠.", "Let's meet at the entrance at nine and walk through it together."))
    ], names: ["s1": L("김민서", "Minseo"), "s2": L("이준호", "Junho"), "s3": L("박지윤", "Jiyoon")]) }
}
