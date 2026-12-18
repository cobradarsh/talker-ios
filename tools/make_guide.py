"""Builds docs/Talker-Guide.pdf: how to use Talker from scratch, with pictures of the app showing invented demo data.

python tools/make_guide.py <folder with the screenshots>

The folder must hold the pictures named in SHOTS below (from tools/sim_test.sh and tools/phone_pass.sh).
"""
import io
import os
import sys

from PIL import Image as PILImage
from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (BaseDocTemplate, Frame, Image, KeepTogether, PageBreak, PageTemplate, Paragraph, Spacer,
                                Table, TableStyle)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs", "Talker-Guide.pdf")

EMBER = colors.HexColor("#F2603F")
ROSE = colors.HexColor("#E8366E")
INK = colors.HexColor("#1B1B1F")
GREY = colors.HexColor("#5C5C66")
PALE = colors.HexColor("#FFF1EC")
LINE = colors.HexColor("#E4E4EA")

SHOTS = {
    "chats": "01-chats-empty.png",
    "me": "11-me.png",
    "key": "12-me-claude.png",
    "new": "14-new-match.png",
    "list": "p01-chats.png",
    "match": "p02-match.png",
    "replies": "p03-replies.png",
    "toast": "p08-toast.png",
    "screenplay": "25-match-screenplay-open.png",
    "topics": "p05-topics.png",
    "deck": "07-deck-food-open.png",
    "restart": "35-restart-empty.png",
    "wayback": "36-restart-result.png",
    "flow": "50-flow-empty.png",
    "flowresult": "51-flow-result.png",
    "cue": "52-cue-first.png",
}


def fonts():
    """Segoe UI when this is Windows, else the built-in Helvetica."""
    try:
        pdfmetrics.registerFont(TTFont("Body", r"C:\Windows\Fonts\segoeui.ttf"))
        pdfmetrics.registerFont(TTFont("Body-Bold", r"C:\Windows\Fonts\segoeuib.ttf"))
        pdfmetrics.registerFont(TTFont("Body-Italic", r"C:\Windows\Fonts\segoeuii.ttf"))
        pdfmetrics.registerFontFamily("Body", normal="Body", bold="Body-Bold", italic="Body-Italic", boldItalic="Body-Bold")
        return "Body", "Body-Bold"
    except Exception:
        return "Helvetica", "Helvetica-Bold"


BODY, BOLD = fonts()

S = {
    "title": ParagraphStyle("title", fontName=BOLD, fontSize=34, leading=40, textColor=INK),
    "sub": ParagraphStyle("sub", fontName=BODY, fontSize=14, leading=20, textColor=GREY),
    "h1": ParagraphStyle("h1", fontName=BOLD, fontSize=19, leading=24, textColor=INK, spaceBefore=4, spaceAfter=6),
    "h2": ParagraphStyle("h2", fontName=BOLD, fontSize=12.5, leading=16, textColor=EMBER, spaceBefore=8, spaceAfter=3),
    "p": ParagraphStyle("p", fontName=BODY, fontSize=10.5, leading=15.5, textColor=INK, spaceAfter=5),
    "step": ParagraphStyle("step", fontName=BODY, fontSize=10.5, leading=15.5, textColor=INK, leftIndent=16, bulletIndent=0, spaceAfter=3),
    "tip": ParagraphStyle("tip", fontName=BODY, fontSize=10, leading=14.5, textColor=INK),
    "cap": ParagraphStyle("cap", fontName=BODY, fontSize=8.5, leading=11, textColor=GREY, alignment=TA_CENTER),
    "cell": ParagraphStyle("cell", fontName=BODY, fontSize=9.8, leading=13.5, textColor=INK),
    "cellb": ParagraphStyle("cellb", fontName=BOLD, fontSize=9.8, leading=13.5, textColor=INK),
}


def P(text, style="p"):
    return Paragraph(text, S[style])


def steps(items):
    return [Paragraph(t, S["step"], bulletText="%d." % (i + 1)) for i, t in enumerate(items)]


def bullets(items):
    return [Paragraph(t, S["step"], bulletText="\u2022") for t in items]


def tip(text, label="Tip"):
    t = Table([[Paragraph("<b>%s.</b> %s" % (label, text), S["tip"])]], colWidths=[None])
    t.setStyle(TableStyle([("BACKGROUND", (0, 0), (-1, -1), PALE), ("LEFTPADDING", (0, 0), (-1, -1), 10),
                           ("RIGHTPADDING", (0, 0), (-1, -1), 10), ("TOPPADDING", (0, 0), (-1, -1), 7),
                           ("BOTTOMPADDING", (0, 0), (-1, -1), 8), ("LINEBEFORE", (0, 0), (0, -1), 3, EMBER)]))
    return t


class Shots:
    def __init__(self, folder):
        self.folder = folder

    def image(self, key, width_mm, crop=None):
        """A phone picture at the given width; `crop` is (top, bottom) as fractions of its height."""
        path = os.path.join(self.folder, SHOTS[key])
        im = PILImage.open(path).convert("RGB")
        w, h = im.size
        if crop:
            im = im.crop((0, int(h * crop[0]), w, int(h * crop[1])))
        im.thumbnail((720, 2400))
        buf = io.BytesIO()
        im.save(buf, "JPEG", quality=86)
        buf.seek(0)
        width = width_mm * mm
        return Image(buf, width=width, height=width * im.size[1] / im.size[0])

    def framed(self, key, width_mm, caption, crop=None):
        t = Table([[self.image(key, width_mm, crop)], [Paragraph(caption, S["cap"])]], colWidths=[width_mm * mm + 6])
        t.setStyle(TableStyle([("ALIGN", (0, 0), (-1, -1), "CENTER"), ("BOX", (0, 0), (0, 0), 0.6, LINE),
                               ("LEFTPADDING", (0, 0), (-1, -1), 3), ("RIGHTPADDING", (0, 0), (-1, -1), 3),
                               ("TOPPADDING", (0, 0), (0, 0), 3), ("BOTTOMPADDING", (0, 0), (0, 0), 3)]))
        return t


def beside(text_flowables, picture, picture_mm, total_mm=174):
    """Text on the left, a phone picture on the right."""
    t = Table([[text_flowables, picture]], colWidths=[(total_mm - picture_mm - 8) * mm, (picture_mm + 8) * mm])
    t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("LEFTPADDING", (0, 0), (-1, -1), 0),
                           ("RIGHTPADDING", (0, 0), (0, 0), 10), ("RIGHTPADDING", (1, 0), (1, 0), 0),
                           ("TOPPADDING", (0, 0), (-1, -1), 0), ("BOTTOMPADDING", (0, 0), (-1, -1), 0)]))
    return t


def page_frame(canvas, doc):
    canvas.saveState()
    canvas.setFillColor(EMBER)
    canvas.rect(0, A4[1] - 6 * mm, A4[0], 6 * mm, stroke=0, fill=1)
    canvas.setFont(BODY, 8.5)
    canvas.setFillColor(GREY)
    canvas.drawString(18 * mm, 11 * mm, "Talker 1.2  \u00b7  how to use it")
    canvas.drawRightString(A4[0] - 18 * mm, 11 * mm, "%d" % doc.page)
    canvas.restoreState()


def build(folder):
    shots = Shots(folder)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    doc = BaseDocTemplate(OUT, pagesize=A4, leftMargin=18 * mm, rightMargin=18 * mm, topMargin=20 * mm, bottomMargin=20 * mm,
                          title="Talker: how to use it", author="Talker", subject="User guide")
    frame = Frame(doc.leftMargin, doc.bottomMargin, doc.width, doc.height, id="main", leftPadding=0, rightPadding=0,
                  topPadding=0, bottomPadding=0)
    doc.addPageTemplates([PageTemplate(id="page", frames=[frame], onPage=page_frame)])
    s = []

    # ---- Cover
    s += [Spacer(1, 16 * mm), P("Talker", "title"), Spacer(1, 3 * mm),
          P("Your pocket conversation coach. How to use it, from the first launch to the first date.", "sub"), Spacer(1, 8 * mm)]
    s.append(beside([
        P("What it does", "h2"),
        P("Talker helps you talk to someone you matched with on Hinge, Bumble or Tinder. You show it her profile or your chat, "
          "and it gives you lines you can send, a <b>screenplay</b> of where the conversation can go, and an endless supply of "
          "fresh topics so it never runs dry."),
        P("It writes only from what is true about you and what she actually said. It is there to make talking easier, not to "
          "turn you into someone else."),
        P("The three tabs", "h2"),
        *bullets(["<b>Chats</b>: your matches. Each one holds her profile notes, the chat so far, and the lines written for it.",
                  "<b>Situations</b> (on Chats): describe what is going on. A first call tonight or a date becomes a detailed "
                  "conversation flow; a chat that stopped or went wrong gets the best way back in.",
                  "<b>Topics</b>: a built-in library of conversation threads, games, rescues and date plans. Works with no internet.",
                  "<b>Me</b>: who you are (so lines sound like you) and your Claude key."]),
        P("Two ways it can work", "h2"),
        *bullets(["<b>With your Claude key</b>: lines are written for her exact words, screenshots are read for you, and it can "
                  "look things up on the web (a band she mentions, a place for a date).",
                  "<b>Without a key</b>: it picks fitting lines from the built-in library. Useful, but not written for her message."]),
        Spacer(1, 2 * mm),
        tip("The pictures in this guide show invented people (Arjun, Ananya, Meera), not real chats.", "Note"),
    ], shots.framed("list", 60, "The Chats tab with three matches"), 60))
    s.append(PageBreak())

    # ---- 1 Setup
    s.append(P("1. Set it up once (5 minutes)", "h1"))
    s.append(beside([
        P("Tell it about you", "h2"),
        *steps(["Open <b>Talker</b> and tap the <b>Me</b> tab.",
                "Fill in <b>Name, Age, City, Work</b>.",
                "<b>Interests</b>: what you really spend time on. Example: <i>filter coffee, long walks, sci-fi novels, badminton</i>.",
                "<b>Stories</b>: the most important box. Small true things you could talk about: a trip that went wrong, the one dish "
                "you cook well, a show you rewatch, something you are learning. Example: <i>got lost in Hampi and found the best "
                "sunset; make a serious rajma; learning the ukulele badly</i>.",
                "<b>Looking for</b>: say it honestly, in a line.",
                "Pick <b>How you like to sound</b>: Warm, Playful, Dry wit, Nerdy or Chill."]),
        tip("Lines are built only from this page. If a line needs a detail Talker does not have, it leaves a <b>[slot]</b> for you "
            "to fill in before sending. The more real detail you give here, the fewer slots you will see."),
    ], shots.framed("me", 52, "Me: About you"), 52))
    s.append(Spacer(1, 4 * mm))
    s.append(beside([
        P("Add your Claude key", "h2"),
        *steps(["In <b>Me</b>, scroll to the <b>Claude</b> card.",
                "Tap <b>Create a key at platform.claude.com</b>, sign in, and create an API key (it starts with <b>sk-ant-</b>). "
                "Copy it.",
                "Back in Talker, tap the paste button next to the key box, then <b>Save key</b>. It is stored in the iPhone's "
                "Keychain.",
                "Tap <b>Check key</b>. It should say Anthropic accepted the key.",
                "<b>Writer</b>: leave it on Opus 5.5 for the best lines. Sonnet 5.5 is faster and half the cost; Haiku 5.5 is the "
                "fastest and plainest.",
                "<b>Look things up</b>: leave it on. It searches for things like a band or a cafe, never for her."]),
        tip("Each answer costs a few US cents of API credit. Talker shows an estimate under every answer and a monthly total in Me. "
            "If Check key mentions a workspace, paste the workspace ID (wrkspc_...) into the box below.", "Cost"),
    ], shots.framed("key", 52, "Me: the Claude card"), 52))
    s.append(PageBreak())

    # ---- 2 First match
    s.append(P("2. Start with a new match", "h1"))
    s.append(P("You have matched and nobody has said anything yet. There are two ways to hand her profile to Talker."))
    s.append(beside([
        P("The quick way: screenshots", "h2"),
        *steps(["In the dating app, open her profile and take one to three <b>screenshots</b> (her prompts, her bio).",
                "Open Talker. On <b>Chats</b>, in the <b>From a screenshot</b> card, tap <b>Last screenshot</b>. It picks up "
                "screenshots taken in the last 15 minutes. (Or tap <b>Choose...</b> to pick any from Photos.)",
                "Check the small previews are the right pictures, then tap <b>Read them and write my lines</b>.",
                "In 10 to 30 seconds Talker creates the match with her name, saves what her profile says, and shows "
                "<b>Your opener</b>: four different first messages."]),
        P("The manual way", "h2"),
        *steps(["Tap the <b>+</b> at the top right of Chats.",
                "Type her first name and pick the app.",
                "Under <b>Her profile</b>, type or paste what stood out: her prompts and answers, what her photos show. A few "
                "lines is enough.",
                "Tap <b>Save and write my opener</b>."]),
        tip("Screenshots need the Claude key. Without a key, use the manual way; you will get openers from the built-in library "
            "matched to words in her profile (dog, trek, coffee, books and so on)."),
    ], shots.framed("new", 52, "New match"), 52))
    s.append(Spacer(1, 3 * mm))
    s.append(P("Choosing an opener", "h2"))
    s += bullets(["Each opener has a small label (Playful, Curious, Warm, Bold) and one grey line saying <b>why it works</b>.",
                  "Pick the one that sounds most like something you would say. If none does, tap the button again for a new set.",
                  "Change words freely. These are starting points, and a line in your own words always lands better."])
    s.append(PageBreak())

    # ---- 3 Sending
    s.append(P("3. Send a line", "h1"))
    s.append(beside([
        *steps(["Tap <b>Copy</b> on the line you like (tapping the text itself also copies it).",
                "A small bar appears: <b>Copied</b> and <b>Open Hinge</b>. Tap it to jump straight to the app.",
                "Paste into the chat. Fill in any <b>[slot]</b>, adjust the wording if you want, and send.",
                "Come back to Talker and tap <b>I sent it</b> on that line. This adds it to the chat log so Talker knows what you "
                "said."]),
        tip("If you forget to tap I sent it, nothing breaks. The next time you give Talker a screenshot of the chat, it reads your "
            "sent messages from the picture and fills the log in for you."),
        P("4. When she replies", "h1"),
        P("This is the part you will use most."),
        *steps(["Take a <b>screenshot</b> of the chat in the dating app.",
                "In Talker open her chat, tap <b>Last screenshot</b>, then the big <b>What do I say?</b> button.",
                "Talker reads the new messages into <b>The chat</b> and writes three replies."]),
        P("No screenshot? Under <b>The chat</b>, keep the switch on <b>She said</b>, tap <b>Paste</b> (or type her message), tap "
          "the arrow, then <b>What do I say?</b>"),
    ], shots.framed("toast", 56, "Copy, then Open Hinge", crop=(0.42, 1.0)), 56))
    s.append(Spacer(1, 4 * mm))
    s.append(beside([
        P("Reading the answer", "h2"),
        *bullets(["<b>The read</b> (top card): <b>Warm</b>, <b>Neutral</b> or <b>Cooling</b>, with a sentence on where things stand. "
                  "It is honest. If she is losing interest it says so and suggests one light message and some space.",
                  "<b>Three replies</b> in different tones. Copy the one that fits.",
                  "<b>Where to steer</b>: what to aim for next, including when it is time to suggest a call or coffee.",
                  "<b>Then, where it can go</b>: one or two threads to open after this exchange.",
                  "<b>Looked up</b>: links to anything it searched for."]),
        tip("While it is writing you can switch to another app. It keeps going for a short while in the background."),
    ], shots.framed("replies", 56, "Say this: the read and the replies", crop=(0.05, 0.86)), 56))
    s.append(PageBreak())

    # ---- 5 Screenplay
    s.append(P("5. The screenplay", "h1"))
    s.append(beside([
        P("When you want the bigger picture and not just the next message, tap <b>Screenplay</b> (bottom right of a chat)."),
        P("Talker writes the next stretch of the conversation as a short play:"),
        *bullets(["<b>Acts</b>, for example Spark, Get curious, Play, Go deeper, Make a plan.",
                  "<b>Beats</b>, numbered. Each beat is one line to send, with the reason it works.",
                  "<b>If she...</b>: tap it to open the branches. For each way she might answer (including a lukewarm one) there "
                  "is a line ready for you.",
                  "The last beat is a plan to talk or meet, built on something she likes and easy for her to decline."]),
        P("How to use it", "h2"),
        *steps(["Send beat 1 when the moment fits. Tap <b>I sent it</b>.",
                "When she answers, open <b>If she...</b> and use the matching line, or tap <b>What do I say?</b> for replies to "
                "her exact words.",
                "Go one beat at a time. Skip any beat that does not feel like you.",
                "You do not have to follow it in order. It is a map, not a script you must recite."]),
        P("Never running dry", "h2"),
        P("At the end of the screenplay tap <b>More threads, keep it going</b>. Talker adds six fresh beats that do not repeat "
          "anything already used: a callback to something she said earlier, a game, and something from her profile you have "
          "not talked about yet. You can tap it as often as you like."),
    ], shots.framed("screenplay", 58, "A beat with its branches open", crop=(0.28, 0.86)), 58))
    s.append(PageBreak())
    s.append(P("6. What Talker remembers about her", "h1"))
    s.append(beside([
        P("At the top of each chat is her card: the profile notes and small gold tags such as <i>Has a beagle called Momo</i>. "
          "Talker adds tags by itself as you chat. These are what make <b>callbacks</b> possible, and callbacks are what make a "
          "conversation feel memorable: she notices that you listened."),
        *bullets(["Tap the <b>pencil</b> to edit her name, profile notes and the list of things you know (one per line).",
                  "Add things you learn outside the app too, for example after a call.",
                  "Hold a message in The chat to copy or remove it.",
                  "The <b>...</b> menu at the top right opens the dating app or deletes the chat."]),
    ], shots.framed("match", 52, "Her card and the chat", crop=(0.05, 0.62)), 52))

    # ---- 7 Restart
    s.append(Spacer(1, 5 * mm))
    s.append(P("7. Restart a conversation that stopped", "h1"))
    s.append(P("Chats go quiet for ordinary reasons: a busy week, a slow reply, small talk that ran out of fuel. <b>Restart a chat</b> "
               "is for exactly that. You describe the situation in your own words and Talker tells you the best way back in, and "
               "how to keep it going this time."))
    s.append(beside([
        P("Describe it", "h2"),
        *steps(["On <b>Chats</b>, tap <b>Situations</b> and choose <b>Restart a chat</b> at the top. From inside a chat you can also "
                "use the <b>...</b> menu, <b>Restart this chat</b>, or the <b>Quiet for N days</b> banner that appears when nothing "
                "new has been logged for three days.",
                "Under <b>What happened?</b> write it the way you would tell a friend: how it was going, who went quiet, how long "
                "ago, and the last thing that was said. Two or three sentences is plenty.",
                "Stuck for words? Tap a starter (<b>I went quiet</b>, <b>She went quiet</b>, <b>It fizzled out</b>, <b>After a "
                "date</b>, <b>She cancelled</b>, <b>I said something wrong</b>, <b>Old match</b>, <b>I asked her out</b>) and finish "
                "the sentence.",
                "<b>About</b>: pick the saved chat it concerns, so her profile notes and your logged messages go along and the "
                "lines can call back to what you talked about. Leave it on <b>No saved chat</b> if there is none.",
                "Optional (with a key): add a screenshot of where the chat stopped.",
                "Tap <b>How do I restart?</b>"]),
        tip("The more honest the description, the better the advice. If the silence was yours, say so. If you said something that "
            "landed badly, write what you said."),
    ], shots.framed("restart", 52, "Restart a chat: describe it"), 52))
    s.append(Spacer(1, 4 * mm))
    s.append(beside([
        P("What you get back", "h2"),
        *bullets(["<b>The read</b>: what most likely happened and how it probably looks from her side, with how open the door "
                  "still is (Warm, Neutral or Cooling).",
                  "<b>The approach</b>: timing and pacing. When to send it, that it is one message only, and how long to wait.",
                  "<b>Send one of these</b>: three restart messages, each a different way in (own the gap lightly, a callback to "
                  "something you talked about, plain and honest). Copy, send, then tap <b>I sent it</b>.",
                  "<b>Avoid</b>: the one thing not to do in this situation.",
                  "<b>Then keep it going</b>: numbered beats for when she answers, each with <b>If she...</b> branches, ending in a "
                  "plan to talk or meet sooner than last time. There is a branch for <b>No reply</b> too."]),
        tip("Talker is honest here. If she said no, unmatched you, is seeing someone or asked for space, it will say the door is "
            "closed and give you at most one gracious closing line. It will not coach you to keep trying.", "Honest by design"),
        P("Without a Claude key the answer comes from 13 built-in playbooks, picked by the words you use. You can also read them "
          "all under <b>Topics, Restart a chat</b>. Your earlier situations stay listed under <b>Earlier</b>; hold one to remove it."),
    ], shots.framed("wayback", 56, "The way back in", crop=(0.05, 0.86)), 56))
    s.append(PageBreak())

    # ---- 8 Plan a call or date
    s.append(P("8. Situation mode: plan a call or a date", "h1"))
    s.append(P("She gave you her number and asked to talk tonight. Or the first date is on Saturday. Describe the situation and "
               "Talker writes a <b>detailed conversation flow</b>: what to say, part by part, for half an hour or more, so that "
               "you never have to wonder what comes next."))
    s.append(beside([
        P("Describe it", "h2"),
        *steps(["On <b>Chats</b>, tap <b>Situations</b> and choose <b>Plan a call or date</b> at the top. From inside a chat, use "
                "the <b>...</b> menu, <b>Plan a call or date</b>.",
                "Under <b>What's coming up?</b> say it the way you would tell a friend. For example: <i>We matched and chatted for "
                "three days on Hinge, mostly about her dog and her trek. Today she gave me her number and asked if we could talk "
                "tonight.</i>",
                "Or tap a starter (<b>She gave me her number</b>, <b>First call tonight</b>, <b>Video call</b>, <b>First date</b>, "
                "<b>Second date</b>, <b>Meeting after a long chat</b>) and finish the sentence.",
                "<b>Long enough for</b>: choose 15, 30, 45 or 60 minutes.",
                "<b>About</b>: pick her saved chat, so the flow picks up what you two already talked about. With a key you can "
                "also add screenshots of the chat.",
                "Tap <b>Write my conversation flow</b>. With Claude this takes about a minute."]),
        tip("Mention real details: what you talked about, a joke you share, something she is looking forward to. They come back "
            "in the flow as callbacks, which is what makes a first call feel easy."),
    ], shots.framed("flow", 52, "Plan a call or date: describe it"), 52))
    s.append(Spacer(1, 4 * mm))
    s.append(beside([
        P("What you get", "h2"),
        *bullets(["<b>The read</b>: what this step means and the frame of mind to go in with.",
                  "<b>How to start</b>: the first minute. Text first to fix a time, call from somewhere quiet, what to say first.",
                  "<b>Send beforehand</b>: two or three short texts to set the call or the date up.",
                  "<b>Avoid</b>: what not to do.",
                  "<b>The flow</b>, in timed parts: a warm-up, picking up your chat, her world, a playful stretch, your turn and "
                  "something a little deeper, landing a plan to meet, and closing well while it is still going nicely. Every step "
                  "has the line to say, why it works, <b>If she...</b> answers, and <b>Your turn</b>: what you can tell about "
                  "yourself there.",
                  "<b>If it goes quiet</b>: pocket questions for a pause, at the end of the flow."]),
        P("Cue cards for the call itself", "h2"),
        P("Tap <b>Open as cue cards</b>. The flow turns into one step per screen in large type, with <b>Next</b> and <b>Back</b>. "
          "The screen stays awake, so you can put the phone on the desk, talk on earphones and glance down when you need the "
          "next idea."),
        tip("It is a map, not a script. Read it through once before the call, choose your own short story for the Your turn step, "
            "and during the call listen more than you look at the cards. If she goes off on a tangent, follow her: that is the "
            "conversation going well. End it yourself while it is still good.", "How to use it"),
        P("Without a Claude key the flow is built from Talker's own call and first-date flows plus topics that fit her profile."),
    ], shots.framed("flowresult", 56, "Your conversation flow", crop=(0.05, 0.86)), 56))
    s.append(PageBreak())

    # ---- 9 Topics
    s.append(P("9. The Topics tab (works with no key and no internet)", "h1"))
    s.append(beside([
        P("Topics is a library you can open any time, even on a plane."),
        *bullets(["<b>Something to say right now</b>: one random thread. Tap <b>Another one</b> until one fits.",
                  "<b>Topics</b>: 16 decks (Food, Trips, Music, Shows, Work, Growing up, Weekends, Hot takes, What ifs, This city, "
                  "Books, A little deeper, Outdoors, Pets, Playful guesses, How it felt) with 89 threads.",
                  "Each thread has the opening line, why it works, <b>If she...</b> branches, and <b>Your turn</b>: how to answer "
                  "the same question yourself.",
                  "<b>Games</b>: two truths and a lie, this or that, would you rather, build a perfect day and more, for when the "
                  "chat feels like an interview.",
                  "<b>Stuck?</b>: what to do when she replies with one word, when you replied late, when you said something "
                  "awkward, when you cannot press send, when it is fading.",
                  "<b>Restart a chat</b>: thirteen situations (you went quiet, she went quiet, it fizzled, after a date, she "
                  "cancelled and more), each with the approach, three messages and what to say next.",
                  "<b>Make a plan</b>: moving to a call, asking for coffee, what to say if she is busy, the day before, and after "
                  "the first date.",
                  "<b>Easy to talk to</b>: fifteen short habits worth reading once.",
                  "Tap the <b>bookmark</b> on any thread to keep it under Saved at the top."]),
        tip("Lines in the library have [slots] in square brackets. Replace them with your own detail before sending."),
    ], shots.framed("deck", 58, "A thread with its branches", crop=(0.05, 0.86)), 58))
    s.append(Spacer(1, 5 * mm))

    # ---- 8 Habits
    s.append(P("10. Habits that make it work", "h1"))
    habits = [
        ("Answer, add, ask", "Reply to what she said, add one small true thing about you, then ask. That one habit stops a chat from "
                             "feeling like an interview."),
        ("Catch her thread", "Her answer usually holds a place, a person or a feeling. Follow the most personal one before asking "
                             "anything new."),
        ("Ask how it felt", "\"What was that like?\" gets a story. \"Where was that?\" gets one word."),
        ("Guess, don't quiz", "A sincere guess about her invites a correction, and being wrong works as well as being right."),
        ("Match her pace", "Roughly mirror her message length and reply speed. Three paragraphs to her one line feels like pressure."),
        ("Make it yours", "Change the words. Send only lines you would be comfortable saying out loud."),
        ("Invite when it is warm", "When she has laughed, you know something real about her and the chat goes both ways, suggest a "
                                   "call or coffee with a day and a place. Do not text for weeks."),
        ("Respect a no", "One light follow-up after silence is fine. After that, let it go. It is rarely about you."),
    ]
    rows = [[Paragraph(a, S["cellb"]), Paragraph(b, S["cell"])] for a, b in habits]
    t = Table(rows, colWidths=[42 * mm, 132 * mm])
    t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("LINEBELOW", (0, 0), (-1, -2), 0.5, LINE),
                           ("TOPPADDING", (0, 0), (-1, -1), 5), ("BOTTOMPADDING", (0, 0), (-1, -1), 6),
                           ("LEFTPADDING", (0, 0), (0, -1), 0)]))
    s.append(t)
    s.append(Spacer(1, 5 * mm))

    # ---- 9 Quick reference
    s.append(P("11. Quick reference", "h1"))
    ref = [
        ("I just matched with someone", "Screenshot her profile. Chats, From a screenshot, Last screenshot, Read them. Or + and paste "
                                        "her profile."),
        ("She replied", "Screenshot the chat. Open her chat, Last screenshot, What do I say?"),
        ("I sent the last message and she has not answered", "Open her chat and tap What next?. It tells you whether to wait."),
        ("I want a plan for the whole conversation", "Open her chat, Screenplay."),
        ("I have run out of things to say", "More threads, keep it going (end of the screenplay), or Topics, Another one."),
        ("She gave me her number, or we have a first call", "Chats, Situations, Plan a call or date. Describe it, pick the minutes, "
                                                            "Write my conversation flow. Then Open as cue cards."),
        ("A first date is coming up", "The same: Chats, Situations, Plan a call or date."),
        ("A chat went quiet or went wrong", "Chats, Situations, Restart a chat. Describe what happened, then How do I restart?"),
        ("She gives one-word answers", "Topics, Stuck?, She's replying with one word."),
        ("I keep rewriting and cannot send", "Topics, Stuck?, I keep rewriting and can't press send."),
        ("I want to ask her out", "Topics, Make a plan. With a key, the screenplay's last beat is written for her."),
        ("I learned something new about her", "Her chat, pencil, add a line under What you know about her."),
        ("A line has [something] in brackets", "That is a slot for your own detail. Fill it in before sending."),
        ("It says the key was not accepted", "Me, Claude, Remove, then paste the key again and tap Check key."),
        ("It says out of credit", "Add credit in the Claude Console under Billing. The key itself is fine."),
        ("Last screenshot finds nothing", "It only takes screenshots from the last 15 minutes. Take a new one or use Choose..."),
        ("I want it gone", "Hold a chat in the list and choose Delete, or use the ... menu inside the chat."),
    ]
    rows = [[Paragraph("<b>When...</b>", S["cellb"]), Paragraph("<b>Do this</b>", S["cellb"])]]
    rows += [[Paragraph(a, S["cell"]), Paragraph(b, S["cell"])] for a, b in ref]
    t = Table(rows, colWidths=[66 * mm, 108 * mm], repeatRows=1)
    t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("BACKGROUND", (0, 0), (-1, 0), PALE),
                           ("LINEBELOW", (0, 0), (-1, -1), 0.5, LINE), ("TOPPADDING", (0, 0), (-1, -1), 5),
                           ("BOTTOMPADDING", (0, 0), (-1, -1), 6)]))
    s.append(t)
    s.append(Spacer(1, 6 * mm))

    # ---- 10 Privacy
    s.append(KeepTogether([
        P("12. Privacy and limits", "h1"),
        *bullets(["Everything is stored only inside Talker on this iPhone. Deleting a chat removes its notes, messages and lines.",
                  "With a key saved, asking for lines sends this to Anthropic's API under your own key: About you, the notes on her "
                  "profile, the chat you logged and any screenshots you attached. Nothing goes anywhere else.",
                  "Before a screenshot is sent you see its preview and can remove it with the small x. Only pictures you attach "
                  "are ever read.",
                  "Talker never searches the web for her as a person. Web lookups are for topics and places.",
                  "The Warm / Neutral / Cooling read is a judgement from the messages, not a fact. Trust your own sense of her too.",
                  "She is a real person. Talker gives you a starting point and some courage; the conversation is still yours."]),
    ]))

    doc.build(s)
    print("wrote", OUT, os.path.getsize(OUT) // 1024, "KB")


if __name__ == "__main__":
    build(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "shots", "guide"))
