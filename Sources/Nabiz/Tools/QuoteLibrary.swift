// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// The quotes and verses behind "Quote of the day", one per line: source | who or where (tr) | who or where (en) |
/// text (tr) | text (en) | a page to read it in context (optional) | where it is in a downloadable book (optional:
/// "quran:2:286", "bible:MAT.5:9"), so the reading window can show the verses around it.
///
/// Only sayings whose source is known: no "Einstein said" that he never said. The scripture lines are our own
/// renderings or public-domain ones (the King James Bible), so nothing here is under someone else's copyright.
/// Kept as text rather than a Swift array literal so the compiler doesn't spend minutes type-checking it.
enum QuoteLibrary {
    static let raw = #"""
world|Sokrates (Platon, Savunma)|Socrates (Plato, Apology)|Sorgulanmamış bir hayat yaşanmaya değmez.|The unexamined life is not worth living.|
world|Delfi Tapınağı|The Temple at Delphi|Kendini bil.|Know thyself.|
world|Herakleitos|Heraclitus|Karakter, insanın kaderidir.|Character is destiny.|
world|Herakleitos|Heraclitus|Aynı nehirde iki kez yıkanılmaz.|No one steps into the same river twice.|
world|Hipokrat, Aforizmalar|Hippocrates, Aphorisms|Hayat kısa, sanat uzun.|Life is short, the art long.|
world|Platon, Devlet|Plato, The Republic|Her işin en önemli kısmı başlangıcıdır.|The beginning is the most important part of the work.|
world|Aristoteles, Politika|Aristotle, Politics|İnsan doğası gereği toplumsal bir varlıktır.|Man is by nature a social animal.|
world|Aristoteles, Nikomakhos'a Etik|Aristotle, Nicomachean Ethics|Bir kırlangıçla bahar gelmez.|One swallow does not make a spring.|
world|Epiküros, Temel Öğretiler|Epicurus, Principal Doctrines|Bilgeliğin mutlu bir hayat için sağladıkları arasında en büyüğü dostluktur.|Of all the things wisdom provides for a happy life, by far the greatest is friendship.|
world|Diyojen (Diogenes Laertios)|Diogenes (Diogenes Laërtius)|Ben dünya vatandaşıyım.|I am a citizen of the world.|
world|Arşimet (İskenderiyeli Pappus)|Archimedes (Pappus of Alexandria)|Bana duracak bir yer verin, dünyayı yerinden oynatayım.|Give me a place to stand and I will move the earth.|
world|Konfüçyüs, Konuşmalar|Confucius, Analects|Kendin için istemediğini başkasına yapma.|What you do not want done to yourself, do not do to others.|
world|Konfüçyüs, Konuşmalar|Confucius, Analects|Bildiğini bildiğini, bilmediğini bilmediğini kabul etmek: bilgi budur.|To know what you know and to know what you do not know: that is knowledge.|
world|Konfüçyüs, Konuşmalar|Confucius, Analects|Öğrenip zamanı gelince uygulamak, ne büyük bir sevinç değil midir?|To learn and, in due time, to put it into practice: is that not a joy?|
world|Mencius|Mencius|Büyük insan, çocuk kalbini kaybetmeyendir.|The great man is one who does not lose his child's heart.|
world|Sun Tzu, Savaş Sanatı|Sun Tzu, The Art of War|Düşmanını ve kendini tanırsan yüz savaşta bile tehlikeye düşmezsin.|Know the enemy and know yourself, and in a hundred battles you will never be in peril.|
world|Seneca, Lucilius'a Mektuplar|Seneca, Letters to Lucilius|Her şey başkasınındır; yalnızca zaman bizimdir.|Nothing is ours except time.|
world|Seneca, Hayatın Kısalığı Üzerine|Seneca, On the Shortness of Life|Kısa bir ömrümüz yok; ömrümüzün çoğunu boşa harcıyoruz.|It is not that we have a short time to live, but that we waste a lot of it.|
world|Seneca, Lucilius'a Mektuplar|Seneca, Letters to Lucilius|İnsan öğretirken öğrenir.|We learn while we teach.|
world|Cicero, Plancius Savunması|Cicero, Pro Plancio|Minnettarlık yalnızca erdemlerin en büyüğü değil, hepsinin anasıdır.|Gratitude is not only the greatest of virtues, but the parent of all the others.|
world|Epiktetos, El Kitabı|Epictetus, Enchiridion|İnsanları üzen olaylar değil, olaylar hakkındaki düşünceleridir.|People are disturbed not by things, but by the views they take of them.|
world|Epiktetos, El Kitabı|Epictetus, Enchiridion|Bazı şeyler elimizdedir, bazıları değildir.|Some things are within our power, while others are not.|
world|Marcus Aurelius, Kendime Düşünceler|Marcus Aurelius, Meditations|İyi bir insanın nasıl olması gerektiğini tartışmayı bırak; öyle biri ol.|Waste no more time arguing about what a good man should be. Be one.|
world|Marcus Aurelius, Kendime Düşünceler|Marcus Aurelius, Meditations|Evren değişimdir; hayatımız, düşüncelerimizin ondan yaptığı şeydir.|The universe is change; our life is what our thoughts make it.|
world|Marcus Aurelius, Kendime Düşünceler|Marcus Aurelius, Meditations|Yolu kesen engel, yolun kendisi olur.|What stands in the way becomes the way.|
world|Sadi, Gülistan|Saadi, Gulistan|Âdemoğulları birbirinin uzuvlarıdır; yaratılışta hepsi aynı özdendir.|Human beings are members of a whole, in creation of one essence and soul.|
world|Mevlana, Mesnevi|Rumi, Masnavi|Dinle, bu ney nasıl şikâyet ediyor; ayrılıkları anlatıyor.|Listen to the reed, how it tells a tale, complaining of separations.|
world|Yunus Emre|Yunus Emre|Gelin tanış olalım, işi kolay kılalım; sevelim, sevilelim, bu dünya kimseye kalmaz.|Come, let us be friends and make things easy; let us love and be loved, for this world is left to no one.|
world|İbn Haldun, Mukaddime|Ibn Khaldun, Muqaddimah|Yenilen, yenenin âdetlerini taklide hep düşkündür.|The vanquished always want to imitate the victor.|
world|İbnü'l-Heysem, Batlamyus Üzerine Şüpheler|Ibn al-Haytham, Doubts Concerning Ptolemy|Hakikati arayan, eskilerin yazdığına güvenen değil, ondan şüphe edendir.|The seeker of truth is not one who trusts the writings of the ancients, but one who doubts them.|
world|Leonardo da Vinci, defterler|Leonardo da Vinci, notebooks|Demir kullanılmazsa paslanır; durgun su bozulur; tembellik de zihnin gücünü tüketir.|Iron rusts from disuse; stagnant water loses its purity; even so does inaction sap the vigour of the mind.|
world|Montaigne|Montaigne|Ne biliyorum ki?|What do I know?|
world|Shakespeare, Hamlet|Shakespeare, Hamlet|Her şeyden önce kendine karşı dürüst ol.|This above all: to thine own self be true.|
world|Shakespeare, Hamlet|Shakespeare, Hamlet|Hiçbir şey kendiliğinden iyi ya da kötü değildir; onu öyle yapan düşüncedir.|There is nothing either good or bad, but thinking makes it so.|
world|Shakespeare, Size Nasıl Geliyorsa|Shakespeare, As You Like It|Bütün dünya bir sahnedir.|All the world's a stage.|
world|Descartes, Yöntem Üzerine Konuşma|Descartes, Discourse on the Method|Düşünüyorum, öyleyse varım.|I think, therefore I am.|
world|Pascal, Düşünceler|Pascal, Pensées|Kalbin, aklın bilmediği nedenleri vardır.|The heart has its reasons which reason knows nothing of.|
world|Spinoza, Etika|Spinoza, Ethics|Değerli her şey, ender olduğu kadar zordur.|All things excellent are as difficult as they are rare.|
world|Isaac Newton, Hooke'a mektup|Isaac Newton, letter to Hooke|Daha uzağı gördüysem, devlerin omuzlarında durduğum içindir.|If I have seen further, it is by standing on the shoulders of giants.|
world|Benjamin Franklin|Benjamin Franklin|İyi yapılmış, iyi söylenmişten iyidir.|Well done is better than well said.|
world|Benjamin Franklin|Benjamin Franklin|Kaybedilen zaman bir daha bulunmaz.|Lost time is never found again.|
world|Voltaire|Voltaire|En iyi, iyinin düşmanıdır.|The best is the enemy of the good.|
world|Kant, Pratik Aklın Eleştirisi|Kant, Critique of Practical Reason|İki şey zihni hep yeni bir hayranlıkla doldurur: üstümdeki yıldızlı gök ve içimdeki ahlak yasası.|Two things fill the mind with ever new admiration: the starry heavens above me and the moral law within me.|
world|Goethe|Goethe|Bilmek yetmez, uygulamak gerekir; istemek yetmez, yapmak gerekir.|Knowing is not enough; we must apply. Willing is not enough; we must do.|
world|Emerson, Kendine Güven|Emerson, Self-Reliance|Büyük olmak, yanlış anlaşılmaktır.|To be great is to be misunderstood.|
world|Emerson, Çemberler|Emerson, Circles|Coşku olmadan hiçbir büyük şey başarılmamıştır.|Nothing great was ever achieved without enthusiasm.|
world|Thoreau, Walden|Thoreau, Walden|Hayatımız ayrıntılarla harcanıp gidiyor. Sadeleştir, sadeleştir.|Our life is frittered away by detail. Simplify, simplify.|
world|Kierkegaard, günlükler|Kierkegaard, journals|Hayat geriye bakarak anlaşılır, ama ileriye doğru yaşanmalıdır.|Life can only be understood backwards; but it must be lived forwards.|
world|Lincoln, ikinci göreve başlama konuşması|Lincoln, second inaugural address|Kimseye kin gütmeden, herkese iyilikle.|With malice toward none, with charity for all.|
world|Charles Darwin, İnsanın Türeyişi|Charles Darwin, The Descent of Man|Cehalet, bilgiden daha sık özgüven doğurur.|Ignorance more frequently begets confidence than does knowledge.|
world|Ada Lovelace|Ada Lovelace|Analitik Makine cebirsel desenler dokur, tıpkı Jacquard tezgâhının çiçek ve yaprak dokuduğu gibi.|The Analytical Engine weaves algebraical patterns just as the Jacquard loom weaves flowers and leaves.|
world|Charlotte Brontë, Jane Eyre|Charlotte Brontë, Jane Eyre|Ben kuş değilim; hiçbir ağ beni tutamaz.|I am no bird; and no net ensnares me.|
world|Tolstoy, Anna Karenina|Tolstoy, Anna Karenina|Bütün mutlu aileler birbirine benzer; her mutsuz aile ise kendince mutsuzdur.|All happy families are alike; each unhappy family is unhappy in its own way.|
world|Tolstoy|Tolstoy|Herkes dünyayı değiştirmeyi düşünür, ama kimse kendini değiştirmeyi düşünmez.|Everyone thinks of changing the world, but no one thinks of changing himself.|
world|Dostoyevski, Karamazov Kardeşler|Dostoevsky, The Brothers Karamazov|Her şeyden önce kendine yalan söyleme.|Above all, don't lie to yourself.|
world|Dostoyevski, Budala|Dostoevsky, The Idiot|Dünyayı güzellik kurtaracak.|Beauty will save the world.|
world|Nietzsche, Putların Alacakaranlığı|Nietzsche, Twilight of the Idols|Yaşamak için bir nedeni olan, hemen her nasıla katlanabilir.|He who has a why to live can bear almost any how.|
world|Nietzsche, Putların Alacakaranlığı|Nietzsche, Twilight of the Idols|Beni öldürmeyen şey güçlendirir.|What does not kill me makes me stronger.|
world|Oscar Wilde, Lady Windermere'in Yelpazesi|Oscar Wilde, Lady Windermere's Fan|Hepimiz çamurun içindeyiz, ama bazılarımız yıldızlara bakıyor.|We are all in the gutter, but some of us are looking at the stars.|
world|Oscar Wilde, Lady Windermere'in Yelpazesi|Oscar Wilde, Lady Windermere's Fan|Deneyim, hatalarımıza verdiğimiz addır.|Experience is simply the name we give our mistakes.|
world|Mark Twain, Ekvator Boyunca|Mark Twain, Following the Equator|Öyle yaşayalım ki öldüğümüzde cenazeci bile üzülsün.|Let us endeavour so to live that when we come to die even the undertaker will be sorry.|
world|Swami Vivekananda|Swami Vivekananda|Kalk, uyan ve hedefe varana dek durma.|Arise, awake, and stop not till the goal is reached.|
world|Helen Keller, İyimserlik|Helen Keller, Optimism|Dünya acıyla dolu olsa da, onun üstesinden gelmekle de doludur.|Although the world is full of suffering, it is full also of the overcoming of it.|
world|Thomas Edison|Thomas Edison|Dahilik yüzde bir ilham, yüzde doksan dokuz terdir.|Genius is one per cent inspiration, ninety-nine per cent perspiration.|
world|Tagore, Başıboş Kuşlar|Tagore, Stray Birds|Güneşi özlediğin için ağlarsan yıldızları da kaçırırsın.|If you shed tears when you miss the sun, you also miss the stars.|
world|Halil Cibran, Ermiş|Kahlil Gibran, The Prophet|Çocuklarınız sizin çocuklarınız değildir; onlar hayatın kendine duyduğu özlemin oğulları ve kızlarıdır.|Your children are not your children. They are the sons and daughters of Life's longing for itself.|
world|Atatürk|Atatürk|Hayatta en hakiki mürşit ilimdir.|The truest guide in life is science.|
world|Atatürk|Atatürk|Yurtta sulh, cihanda sulh.|Peace at home, peace in the world.|
world|Einstein|Einstein|Hayal gücü bilgiden daha önemlidir.|Imagination is more important than knowledge.|
world|Einstein, oğluna mektup|Einstein, letter to his son|Hayat bisiklete binmek gibidir; dengeni korumak için hareket etmen gerekir.|Life is like riding a bicycle. To keep your balance you must keep moving.|
world|Einstein|Einstein|Önemli olan soru sormayı bırakmamaktır.|The important thing is not to stop questioning.|
world|Marie Curie|Marie Curie|Hayatta korkulacak bir şey yoktur, yalnızca anlaşılacak şeyler vardır.|Nothing in life is to be feared, it is only to be understood.|
world|Gandhi|Gandhi|Zayıf olan affedemez; affetmek güçlülerin niteliğidir.|The weak can never forgive. Forgiveness is the attribute of the strong.|
world|Virginia Woolf, Kendine Ait Bir Oda|Virginia Woolf, A Room of One's Own|Kurmaca yazacak bir kadının parası ve kendine ait bir odası olmalı.|A woman must have money and a room of her own if she is to write fiction.|
world|Bertrand Russell|Bertrand Russell|Sorunun kökü şu: Bugün aptallar kendinden emin, akıllılar ise şüpheyle dolu.|The trouble is that in the modern world the stupid are cocksure while the intelligent are full of doubt.|
world|Saint-Exupéry, Küçük Prens|Saint-Exupéry, The Little Prince|İnsan ancak yüreğiyle doğruyu görebilir; asıl görülmesi gereken gözle görülmez.|It is only with the heart that one can see rightly; what is essential is invisible to the eye.|
world|Saint-Exupéry, Küçük Prens|Saint-Exupéry, The Little Prince|Evcilleştirdiğin şeyden sonsuza dek sorumlusun.|You become responsible, forever, for what you have tamed.|
world|Anne Frank, Hatıra Defteri|Anne Frank, Diary|Dünyayı iyileştirmeye başlamak için kimsenin bir an bile beklemesi gerekmemesi ne harika.|How wonderful it is that nobody need wait a single moment before starting to improve the world.|
world|Albert Camus, Tipasa'ya Dönüş|Albert Camus, Return to Tipasa|Kışın ortasında, içimde yenilmez bir yaz olduğunu öğrendim.|In the midst of winter, I found there was, within me, an invincible summer.|
world|Alan Turing|Alan Turing|Önümüzü ancak kısa bir mesafe görebiliriz, ama orada yapılacak çok şey görürüz.|We can only see a short distance ahead, but we can see plenty there that needs to be done.|
world|Aşık Veysel|Aşık Veysel|Benim sadık yârim kara topraktır.|My one faithful love is the dark earth.|
world|Yuri Gagarin|Yuri Gagarin|Dünyanın güzelliğine hayran kaldım. İnsanlar, bu güzelliği koruyalım ve çoğaltalım, yok etmeyelim.|I marvelled at the beauty of our planet. People of the world, let us safeguard and enhance this beauty, not destroy it.|
world|Neil Armstrong|Neil Armstrong|Bir insan için küçük, insanlık için dev bir adım.|That's one small step for man, one giant leap for mankind.|
world|Martin Luther King|Martin Luther King|Karanlık karanlığı kovamaz, bunu yalnızca ışık yapar. Nefret nefreti kovamaz, bunu yalnızca sevgi yapar.|Darkness cannot drive out darkness; only light can do that. Hate cannot drive out hate; only love can do that.|
world|Viktor Frankl, İnsanın Anlam Arayışı|Viktor Frankl, Man's Search for Meaning|İnsandan her şey alınabilir, bir şey dışında: hangi koşulda olursa olsun tavrını seçme özgürlüğü.|Everything can be taken from a man but one thing: the freedom to choose one's attitude in any given set of circumstances.|
world|Eleanor Roosevelt|Eleanor Roosevelt|Yapamayacağını düşündüğün şeyi yapmalısın.|You must do the thing you think you cannot do.|
world|Nelson Mandela, Özgürlüğe Giden Uzun Yol|Nelson Mandela, Long Walk to Freedom|Cesaretin korkunun yokluğu değil, ona karşı zafer olduğunu öğrendim.|I learned that courage was not the absence of fear, but the triumph over it.|
world|Richard Feynman|Richard Feynman|İlk ilke kendini kandırmamaktır; ve kandırılması en kolay kişi sensin.|The first principle is that you must not fool yourself, and you are the easiest person to fool.|
world|Carl Sagan, Kozmos|Carl Sagan, Cosmos|Biz, evrenin kendini tanımasının bir yoluyuz.|We are a way for the cosmos to know itself.|
world|Grace Hopper|Grace Hopper|Af dilemek, izin istemekten daha kolaydır.|It's easier to ask forgiveness than it is to get permission.|
world|Muhammed Ali|Muhammad Ali|Kelebek gibi uç, arı gibi sok.|Float like a butterfly, sting like a bee.|
world|Bruce Lee|Bruce Lee|Su gibi ol, dostum.|Be water, my friend.|
world|Steve Jobs, Stanford konuşması|Steve Jobs, Stanford address|Aç kalın, budala kalın.|Stay hungry. Stay foolish.|
world|Malala Yusufzay, BM konuşması|Malala Yousafzai, UN address|Bir çocuk, bir öğretmen, bir kitap ve bir kalem dünyayı değiştirebilir.|One child, one teacher, one book, one pen can change the world.|
islam|Bakara 2:286|Al-Baqarah 2:286|Allah hiç kimseye gücünün yetmeyeceği bir yük yüklemez.|God does not burden any soul with more than it can bear.|https://quran.com/2/286|quran:2:286
islam|İnşirah 94:5|Ash-Sharh 94:5|Şüphesiz güçlükle beraber bir kolaylık vardır.|Indeed, with hardship comes ease.|https://quran.com/94/5|quran:94:5
islam|Bakara 2:153|Al-Baqarah 2:153|Sabır ve namazla yardım dileyin. Şüphesiz Allah sabredenlerle beraberdir.|Seek help through patience and prayer. God is with those who are patient.|https://quran.com/2/153|quran:2:153
islam|Ra'd 13:28|Ar-Ra'd 13:28|Bilin ki kalpler ancak Allah'ı anmakla huzur bulur.|Truly, in the remembrance of God do hearts find rest.|https://quran.com/13/28|quran:13:28
islam|Hucurat 49:13|Al-Hujurat 49:13|Sizi birbirinizi tanıyasınız diye halklara ve kabilelere ayırdık.|We made you into nations and tribes so that you may come to know one another.|https://quran.com/49/13|quran:49:13
islam|Maide 5:32|Al-Ma'idah 5:32|Kim bir canı kurtarırsa bütün insanları kurtarmış gibidir.|Whoever saves one life, it is as if they had saved all of humanity.|https://quran.com/5/32|quran:5:32
islam|Bakara 2:256|Al-Baqarah 2:256|Dinde zorlama yoktur.|There is no compulsion in religion.|https://quran.com/2/256|quran:2:256
islam|Taha 20:114|Ta-Ha 20:114|Rabbim, ilmimi artır.|My Lord, increase me in knowledge.|https://quran.com/20/114|quran:20:114
islam|Zümer 39:53|Az-Zumar 39:53|Allah'ın rahmetinden ümidinizi kesmeyin.|Do not despair of the mercy of God.|https://quran.com/39/53|quran:39:53
islam|Fussilet 41:34|Fussilat 41:34|İyilikle kötülük bir olmaz. Kötülüğü en güzel olanla sav.|Good and evil are not equal. Repel evil with what is better.|https://quran.com/41/34|quran:41:34
islam|İsra 17:24|Al-Isra 17:24|Rabbim, onlar beni küçükken nasıl yetiştirdilerse sen de onlara öyle merhamet et.|My Lord, have mercy on them as they raised me when I was small.|https://quran.com/17/24|quran:17:24
islam|Âl-i İmran 3:134|Al Imran 3:134|Öfkesini yutar, insanları affeder; Allah iyilik yapanları sever.|They restrain their anger and pardon people; and God loves those who do good.|https://quran.com/3/134|quran:3:134
islam|Talak 65:3|At-Talaq 65:3|Kim Allah'a güvenirse O, ona yeter.|Whoever puts their trust in God, He is enough for them.|https://quran.com/65/3|quran:65:3
islam|Bakara 2:186|Al-Baqarah 2:186|Kullarım sana beni sorarsa, bilsinler ki ben çok yakınım.|When My servants ask you about Me, I am near.|https://quran.com/2/186|quran:2:186
islam|Kaf 50:16|Qaf 50:16|Biz insana şah damarından daha yakınız.|We are closer to him than his jugular vein.|https://quran.com/50/16|quran:50:16
islam|Necm 53:39|An-Najm 53:39|İnsan için kendi emeğinden başka bir şey yoktur.|A person has nothing except what they strive for.|https://quran.com/53/39|quran:53:39
islam|Nisa 4:135|An-Nisa 4:135|Kendiniz ya da yakınlarınız aleyhine de olsa adaleti ayakta tutun.|Stand firm for justice, even against yourselves or your relatives.|https://quran.com/4/135|quran:4:135
islam|Lokman 31:19|Luqman 31:19|Yürüyüşünde ölçülü ol, sesini alçalt.|Be moderate in your pace and lower your voice.|https://quran.com/31/19|quran:31:19
islam|Asr 103:1-3|Al-Asr 103:1-3|Zamana yemin olsun ki insan ziyandadır; iyilik yapan, birbirine hakkı ve sabrı öğütleyenler hariç.|By time, mankind is surely in loss, except those who do good and urge one another to truth and patience.|https://quran.com/103|quran:103:1-3
islam|Furkan 25:63|Al-Furqan 25:63|Rahman'ın kulları yeryüzünde alçakgönüllü yürür; cahiller laf atınca "selam" der geçerler.|The servants of the Merciful walk humbly on the earth, and when the ignorant address them, they say "peace".|https://quran.com/25/63|quran:25:63
islam|Nahl 16:125|An-Nahl 16:125|Rabbinin yoluna hikmetle ve güzel öğütle çağır.|Invite to the way of your Lord with wisdom and good counsel.|https://quran.com/16/125|quran:16:125
islam|Duha 93:3|Ad-Duha 93:3|Rabbin seni terk etmedi, sana darılmadı da.|Your Lord has not forsaken you, nor is He displeased.|https://quran.com/93/3|quran:93:3
islam|Bakara 2:83|Al-Baqarah 2:83|İnsanlara güzel söz söyleyin.|Speak kindly to people.|https://quran.com/2/83|quran:2:83
islam|Bakara 2:152|Al-Baqarah 2:152|Siz beni anın ki ben de sizi anayım.|Remember Me, and I will remember you.|https://quran.com/2/152|quran:2:152
islam|Hadis, Buhârî 1|Hadith, Bukhari 1|Ameller niyetlere göredir.|Actions are judged by intentions.|https://sunnah.com/bukhari:1
islam|Hadis, Buhârî 13|Hadith, Bukhari 13|Kendiniz için istediğinizi kardeşiniz için de istemedikçe iman etmiş olmazsınız.|None of you truly believes until he wishes for his brother what he wishes for himself.|https://sunnah.com/bukhari:13
islam|Hadis, Buhârî 69|Hadith, Bukhari 69|Kolaylaştırın, zorlaştırmayın; müjdeleyin, nefret ettirmeyin.|Make things easy, not hard; give good news, do not drive people away.|https://sunnah.com/bukhari:69
islam|Hadis, Buhârî 6114|Hadith, Bukhari 6114|Güçlü kişi güreşte yenen değil, öfkelendiğinde kendine hâkim olandır.|The strong one is not the one who wins at wrestling, but the one who controls himself when angry.|https://sunnah.com/bukhari:6114
islam|Hadis, Buhârî 6018|Hadith, Bukhari 6018|Allah'a ve ahiret gününe inanan ya hayır söylesin ya sussun.|Whoever believes in God and the Last Day, let him speak good or keep silent.|https://sunnah.com/bukhari:6018
islam|Hadis, Buhârî 5997|Hadith, Bukhari 5997|Merhamet etmeyene merhamet olunmaz.|Whoever shows no mercy will be shown no mercy.|https://sunnah.com/bukhari:5997
islam|Hadis, Tirmizî 1956|Hadith, Tirmidhi 1956|Kardeşinin yüzüne gülümsemen sadakadır.|Your smile for your brother is charity.|https://sunnah.com/tirmidhi:1956
christianity|Matta 5:9|Matthew 5:9|Ne mutlu barışı sağlayanlara! Onlara Tanrı'nın çocukları denecek.|Blessed are the peacemakers: for they shall be called the children of God.|https://www.biblegateway.com/passage/?search=Matthew+5&version=KJV|bible:MAT.5:9
christianity|Matta 5:8|Matthew 5:8|Ne mutlu yüreği temiz olanlara! Onlar Tanrı'yı görecekler.|Blessed are the pure in heart: for they shall see God.|https://www.biblegateway.com/passage/?search=Matthew+5&version=KJV|bible:MAT.5:8
christianity|Matta 5:44|Matthew 5:44|Düşmanlarınızı sevin, size lanet edene iyi dileyin, sizden nefret edene iyilik yapın.|Love your enemies, bless them that curse you, do good to them that hate you.|https://www.biblegateway.com/passage/?search=Matthew+5&version=KJV|bible:MAT.5:44
christianity|Matta 6:21|Matthew 6:21|Hazineniz neredeyse yüreğiniz de orada olacaktır.|For where your treasure is, there will your heart be also.|https://www.biblegateway.com/passage/?search=Matthew+6&version=KJV|bible:MAT.6:21
christianity|Matta 6:34|Matthew 6:34|Yarın için kaygılanmayın; yarın kendi kaygısını çeker. Her günün derdi kendine yeter.|Take therefore no thought for the morrow: for the morrow shall take thought for the things of itself.|https://www.biblegateway.com/passage/?search=Matthew+6&version=KJV|bible:MAT.6:34
christianity|Matta 7:1|Matthew 7:1|Yargılamayın ki yargılanmayasınız.|Judge not, that ye be not judged.|https://www.biblegateway.com/passage/?search=Matthew+7&version=KJV|bible:MAT.7:1
christianity|Matta 7:7|Matthew 7:7|Dileyin, size verilecek; arayın, bulacaksınız; kapıyı çalın, size açılacak.|Ask, and it shall be given you; seek, and ye shall find; knock, and it shall be opened unto you.|https://www.biblegateway.com/passage/?search=Matthew+7&version=KJV|bible:MAT.7:7
christianity|Matta 7:12|Matthew 7:12|İnsanların size nasıl davranmasını istiyorsanız, siz de onlara öyle davranın.|All things whatsoever ye would that men should do to you, do ye even so to them.|https://www.biblegateway.com/passage/?search=Matthew+7&version=KJV|bible:MAT.7:12
christianity|Matta 11:28|Matthew 11:28|Ey bütün yorgunlar ve yükü ağır olanlar, bana gelin; ben size huzur veririm.|Come unto me, all ye that labour and are heavy laden, and I will give you rest.|https://www.biblegateway.com/passage/?search=Matthew+11&version=KJV|bible:MAT.11:28
christianity|Yuhanna 13:34|John 13:34|Size yeni bir buyruk veriyorum: Birbirinizi sevin.|A new commandment I give unto you, That ye love one another.|https://www.biblegateway.com/passage/?search=John+13&version=KJV|bible:JOH.13:34
christianity|Elçilerin İşleri 20:35|Acts 20:35|Vermek, almaktan daha büyük mutluluktur.|It is more blessed to give than to receive.|https://www.biblegateway.com/passage/?search=Acts+20&version=KJV|bible:ACT.20:35
christianity|Romalılar 12:21|Romans 12:21|Kötülüğe yenilme, kötülüğü iyilikle yen.|Be not overcome of evil, but overcome evil with good.|https://www.biblegateway.com/passage/?search=Romans+12&version=KJV|bible:ROM.12:21
christianity|1. Korintliler 13:4|1 Corinthians 13:4|Sevgi sabırlıdır, sevgi şefkatlidir; sevgi kıskanmaz.|Charity suffereth long, and is kind; charity envieth not.|https://www.biblegateway.com/passage/?search=1+Corinthians+13&version=KJV|bible:1CO.13:4
christianity|1. Korintliler 13:13|1 Corinthians 13:13|Şimdi şu üçü kalıyor: iman, umut, sevgi. Bunların en üstünü de sevgidir.|And now abideth faith, hope, charity, these three; but the greatest of these is charity.|https://www.biblegateway.com/passage/?search=1+Corinthians+13&version=KJV|bible:1CO.13:13
christianity|Galatyalılar 6:9|Galatians 6:9|İyilik yapmaktan usanmayalım; vakti gelince biçeceğiz.|And let us not be weary in well doing: for in due season we shall reap, if we faint not.|https://www.biblegateway.com/passage/?search=Galatians+6&version=KJV|bible:GAL.6:9
christianity|Efesliler 4:26|Ephesians 4:26|Öfkeniz güneş batıncaya dek sürmesin.|Let not the sun go down upon your wrath.|https://www.biblegateway.com/passage/?search=Ephesians+4&version=KJV|bible:EPH.4:26
christianity|Efesliler 4:32|Ephesians 4:32|Birbirinize karşı iyi yürekli ve şefkatli olun, birbirinizi bağışlayın.|And be ye kind one to another, tenderhearted, forgiving one another.|https://www.biblegateway.com/passage/?search=Ephesians+4&version=KJV|bible:EPH.4:32
christianity|Filipililer 4:13|Philippians 4:13|Beni güçlendiren Mesih aracılığıyla her şeyi yapabilirim.|I can do all things through Christ which strengtheneth me.|https://www.biblegateway.com/passage/?search=Philippians+4&version=KJV|bible:PHI.4:13
christianity|2. Timoteos 1:7|2 Timothy 1:7|Tanrı bize korku ruhu değil, güç, sevgi ve sağduyu ruhu vermiştir.|For God hath not given us the spirit of fear; but of power, and of love, and of a sound mind.|https://www.biblegateway.com/passage/?search=2+Timothy+1&version=KJV|bible:2TI.1:7
christianity|İbraniler 13:2|Hebrews 13:2|Konuksever olmayı unutmayın; bazıları bunu yaparak farkında olmadan melekleri ağırladı.|Be not forgetful to entertain strangers: for thereby some have entertained angels unawares.|https://www.biblegateway.com/passage/?search=Hebrews+13&version=KJV|bible:HEB.13:2
christianity|Yakup 1:19|James 1:19|Herkes dinlemekte çabuk, konuşmakta yavaş, öfkelenmekte yavaş olsun.|Let every man be swift to hear, slow to speak, slow to wrath.|https://www.biblegateway.com/passage/?search=James+1&version=KJV|bible:JAM.1:19
christianity|1. Yuhanna 4:18|1 John 4:18|Sevgide korku yoktur; tam sevgi korkuyu dışarı atar.|There is no fear in love; but perfect love casteth out fear.|https://www.biblegateway.com/passage/?search=1+John+4&version=KJV|bible:1JO.4:18
judaism|Levililer 19:18|Leviticus 19:18|Komşunu kendin gibi sev.|Love your neighbour as yourself.|https://www.sefaria.org/Leviticus.19.18|bible:LEV.19:18
judaism|Çıkış 23:9|Exodus 23:9|Yabancıya baskı yapma; yabancının ne hissettiğini bilirsiniz, çünkü siz de Mısır'da yabancıydınız.|Do not oppress a stranger; you know the heart of a stranger, for you were strangers in Egypt.|https://www.sefaria.org/Exodus.23.9|bible:EXO.23:9
judaism|Yasa'nın Tekrarı 16:20|Deuteronomy 16:20|Adaleti, yalnızca adaleti izleyeceksin.|Justice, justice shall you pursue.|https://www.sefaria.org/Deuteronomy.16.20|bible:DEU.16:20
judaism|Mika 6:8|Micah 6:8|Senden istenen şu: adaleti uygulamak, iyiliği sevmek ve Tanrın'la alçakgönüllü yürümek.|What is required of you: to do justice, to love kindness, and to walk humbly with your God.|https://www.sefaria.org/Micah.6.8|bible:MIC.6:8
judaism|Yeşaya 2:4|Isaiah 2:4|Kılıçlarını döverek saban demiri yapacaklar; artık savaşı öğrenmeyecekler.|They shall beat their swords into ploughshares, and they shall learn war no more.|https://www.sefaria.org/Isaiah.2.4|bible:ISA.2:4
judaism|Vaiz 3:1|Ecclesiastes 3:1|Her şeyin bir mevsimi, göğün altındaki her işin bir zamanı vardır.|To everything there is a season, and a time to every purpose under heaven.|https://www.sefaria.org/Ecclesiastes.3.1|bible:ECC.3:1
judaism|Vaiz 4:9|Ecclesiastes 4:9|İki kişi bir kişiden iyidir.|Two are better than one.|https://www.sefaria.org/Ecclesiastes.4.9|bible:ECC.4:9
judaism|Süleyman'ın Özdeyişleri 15:1|Proverbs 15:1|Yumuşak cevap öfkeyi yatıştırır; sert söz öfkeyi alevlendirir.|A gentle answer turns away wrath, but a harsh word stirs up anger.|https://www.sefaria.org/Proverbs.15.1|bible:PRO.15:1
judaism|Süleyman'ın Özdeyişleri 16:32|Proverbs 16:32|Geç öfkelenen yiğitten, kendine hâkim olan şehir fethedenden iyidir.|One slow to anger is better than the mighty, and one who rules his spirit than one who takes a city.|https://www.sefaria.org/Proverbs.16.32|bible:PRO.16:32
judaism|Süleyman'ın Özdeyişleri 17:22|Proverbs 17:22|Neşeli yürek iyi bir ilaçtır.|A joyful heart is good medicine.|https://www.sefaria.org/Proverbs.17.22|bible:PRO.17:22
judaism|Süleyman'ın Özdeyişleri 27:17|Proverbs 27:17|Demir demiri biler, insan da insanı.|As iron sharpens iron, so one person sharpens another.|https://www.sefaria.org/Proverbs.27.17|bible:PRO.27:17
judaism|Mezmurlar 118:24|Psalms 118:24|Bu, Rab'bin yarattığı gündür; sevinelim ve mutlu olalım.|This is the day the Lord has made; let us rejoice and be glad in it.|https://www.sefaria.org/Psalms.118.24|bible:PSA.118:24
judaism|Pirke Avot 1:14 (Hillel)|Pirkei Avot 1:14 (Hillel)|Ben kendim için değilsem, kim benim için olur? Yalnız kendim içinsem, neyim? Şimdi değilse, ne zaman?|If I am not for myself, who will be for me? If I am only for myself, what am I? And if not now, when?|https://www.sefaria.org/Pirkei_Avot.1.14
judaism|Pirke Avot 1:15 (Şammay)|Pirkei Avot 1:15 (Shammai)|Herkesi güler yüzle karşıla.|Receive every person with a cheerful face.|https://www.sefaria.org/Pirkei_Avot.1.15
judaism|Pirke Avot 1:17|Pirkei Avot 1:17|Asıl olan söz değil, yapılan iştir.|Not study but deed is the main thing.|https://www.sefaria.org/Pirkei_Avot.1.17
judaism|Pirke Avot 2:4 (Hillel)|Pirkei Avot 2:4 (Hillel)|Onun yerinde durmadan kimseyi yargılama.|Do not judge your fellow until you have stood in his place.|https://www.sefaria.org/Pirkei_Avot.2.4
judaism|Pirke Avot 2:16 (Tarfon)|Pirkei Avot 2:16 (Tarfon)|İşi bitirmek sana düşmez, ama ondan el çekmekte de özgür değilsin.|It is not your duty to finish the work, but neither are you free to desist from it.|https://www.sefaria.org/Pirkei_Avot.2.16
judaism|Pirke Avot 4:1 (Ben Zoma)|Pirkei Avot 4:1 (Ben Zoma)|Bilge kimdir? Herkesten öğrenen. Zengin kimdir? Payına razı olan.|Who is wise? One who learns from every person. Who is rich? One who is content with his portion.|https://www.sefaria.org/Pirkei_Avot.4.1
judaism|Talmud, Şabat 31a (Hillel)|Talmud, Shabbat 31a (Hillel)|Sana nefret ettiren şeyi kimseye yapma; Tora'nın tamamı budur, gerisi açıklamadır.|What is hateful to you, do not do to your fellow. That is the whole Torah; the rest is commentary.|https://www.sefaria.org/Shabbat.31a
judaism|Mişna, Sanhedrin 4:5|Mishnah, Sanhedrin 4:5|Tek bir canı kurtaran, bütün bir dünyayı kurtarmış gibidir.|Whoever saves a single life, it is as if they had saved an entire world.|https://www.sefaria.org/Mishnah_Sanhedrin.4.5
buddhism|Dhammapada 5|Dhammapada 5|Nefret, nefretle asla dinmez; yalnızca nefretsizlikle diner. Bu, ebedî bir yasadır.|Hatred is never appeased by hatred; by non-hatred alone is hatred appeased. This is an eternal law.|https://suttacentral.net/dhp1-20
buddhism|Dhammapada 1|Dhammapada 1|Zihin her şeyin önündedir; her şey zihinle başlar, zihinle biçimlenir.|Mind precedes all things; they are led by mind and made by mind.|https://suttacentral.net/dhp1-20
buddhism|Dhammapada 21|Dhammapada 21|Dikkatli olmak ölümsüzlüğün, dikkatsizlik ölümün yoludur.|Heedfulness is the path to the deathless; heedlessness is the path to death.|https://suttacentral.net/dhp21-32
buddhism|Dhammapada 50|Dhammapada 50|Başkalarının kusurlarına değil, kendi yaptığına ve yapmadığına bak.|Look not at the faults of others, but at what you yourself have done and left undone.|https://suttacentral.net/dhp44-59
buddhism|Dhammapada 80|Dhammapada 80|Sulamacı suyu yönlendirir, okçu oku düzeltir, marangoz tahtayı biçimlendirir; bilge kendini biçimlendirir.|Irrigators guide water, fletchers straighten arrows, carpenters shape wood; the wise shape themselves.|https://suttacentral.net/dhp76-89
buddhism|Dhammapada 81|Dhammapada 81|Sağlam bir kaya rüzgârla sarsılmadığı gibi, bilge de övgü ve yergiyle sarsılmaz.|As a solid rock is not shaken by the wind, so the wise are not moved by praise or blame.|https://suttacentral.net/dhp76-89
buddhism|Dhammapada 100|Dhammapada 100|Bin boş sözden, duyunca huzur veren tek bir yararlı söz iyidir.|Better than a thousand useless words is one useful word that brings peace.|https://suttacentral.net/dhp100-115
buddhism|Dhammapada 103|Dhammapada 103|Savaşta bin kez bin kişiyi yenmektense kendini yenmek daha büyük zaferdir.|Better than conquering a thousand times a thousand men in battle is to conquer oneself.|https://suttacentral.net/dhp100-115
buddhism|Dhammapada 121|Dhammapada 121|Kötülüğü hafife alma; damla damla dolar testi.|Do not think lightly of evil; drop by drop the water pot is filled.|https://suttacentral.net/dhp116-128
buddhism|Dhammapada 160|Dhammapada 160|İnsan kendi kendinin dayanağıdır; başka kim olabilir ki?|One is one's own refuge; who else could be the refuge?|https://suttacentral.net/dhp157-166
buddhism|Dhammapada 183|Dhammapada 183|Kötülükten kaçınmak, iyiliği geliştirmek ve zihni arındırmak: Budaların öğretisi budur.|To avoid all evil, to cultivate good, and to purify one's mind: this is the teaching of the Buddhas.|https://suttacentral.net/dhp179-196
buddhism|Dhammapada 197|Dhammapada 197|Düşmanlık edenler arasında düşmanlık etmeden ne mutlu yaşarız.|Happily indeed we live, friendly amid the hostile.|https://suttacentral.net/dhp197-208
buddhism|Dhammapada 204|Dhammapada 204|Sağlık en büyük kazanç, kanaat en büyük zenginlik, güvenilir dost en iyi akrabadır.|Health is the greatest gift, contentment the greatest wealth, a trusted friend the best of kin.|https://suttacentral.net/dhp197-208
buddhism|Dhammapada 223|Dhammapada 223|Öfkeyi öfkesizlikle, kötüyü iyilikle, cimriyi cömertlikle, yalancıyı doğrulukla yen.|Overcome anger by non-anger, evil by good, the miser by giving, the liar by truth.|https://suttacentral.net/dhp221-234
buddhism|Dhammapada 252|Dhammapada 252|Başkalarının kusuru kolay görülür, insanın kendi kusuru zor.|Easily seen are the faults of others, hard indeed to see are one's own.|https://suttacentral.net/dhp235-255
buddhism|Dhammapada 276|Dhammapada 276|Çabayı sen göstermelisin; Budalar yalnızca yolu gösterir.|You yourselves must strive; the Buddhas only point the way.|https://suttacentral.net/dhp273-289
hinduism|Bhagavad Gita 2:47|Bhagavad Gita 2.47|Hakkın yalnızca eylemedir, asla meyvelerine değil.|You have a right to your actions, but never to their fruits.|https://www.holy-bhagavad-gita.org/chapter/2/verse/47
hinduism|Bhagavad Gita 2:48|Bhagavad Gita 2.48|Başarıda da başarısızlıkta da dengede kal; bu dengeye yoga denir.|Be even-minded in success and failure; such evenness of mind is called yoga.|https://www.holy-bhagavad-gita.org/chapter/2/verse/48
hinduism|Bhagavad Gita 2:14|Bhagavad Gita 2.14|Sıcak ve soğuk, sevinç ve acı gelip geçicidir; onlara katlan.|Heat and cold, pleasure and pain come and go; they are fleeting, so endure them.|https://www.holy-bhagavad-gita.org/chapter/2/verse/14
hinduism|Bhagavad Gita 3:35|Bhagavad Gita 3.35|Kusurlu da olsa kendi yolun, başkasının iyi yürünmüş yolundan iyidir.|Better is one's own path, though imperfect, than another's path well walked.|https://www.holy-bhagavad-gita.org/chapter/3/verse/35
hinduism|Bhagavad Gita 4:38|Bhagavad Gita 4.38|Bu dünyada bilgi kadar arındıran bir şey yoktur.|There is nothing in this world as purifying as knowledge.|https://www.holy-bhagavad-gita.org/chapter/4/verse/38
hinduism|Bhagavad Gita 5:18|Bhagavad Gita 5.18|Bilge; bilgine, ineğe, file, köpeğe ve dışlanmışa aynı gözle bakar.|The wise see with equal eye a learned sage, a cow, an elephant, a dog and an outcast.|https://www.holy-bhagavad-gita.org/chapter/5/verse/18
hinduism|Bhagavad Gita 6:5|Bhagavad Gita 6.5|İnsan kendini kendiyle yükseltmeli, alçaltmamalı; çünkü insanın dostu da düşmanı da kendisidir.|Lift yourself by yourself; do not let yourself sink. You alone are your own friend, and your own enemy.|https://www.holy-bhagavad-gita.org/chapter/6/verse/5
hinduism|Bhagavad Gita 6:17|Bhagavad Gita 6.17|Yemesinde, eğlencesinde, uykusunda ve uyanıklığında ölçülü olana yoga acıyı dindirir.|For one who is moderate in eating, recreation, sleep and waking, yoga ends sorrow.|https://www.holy-bhagavad-gita.org/chapter/6/verse/17
hinduism|Bhagavad Gita 6:35|Bhagavad Gita 6.35|Zihin huzursuzdur ve zor zapt edilir; ama alıştırma ve bağlanmamakla zapt edilir.|The mind is restless and hard to hold, but it is held by practice and detachment.|https://www.holy-bhagavad-gita.org/chapter/6/verse/35
hinduism|Bhagavad Gita 12:13|Bhagavad Gita 12.13|Hiçbir canlıdan nefret etmeyen, dost ve merhametli olan bana sevgilidir.|One who hates no being, who is friendly and compassionate, is dear to Me.|https://www.holy-bhagavad-gita.org/chapter/12/verse/13
hinduism|Bhagavad Gita 16:21|Bhagavad Gita 16.21|Kendini yıkan üç kapı vardır: şehvet, öfke ve açgözlülük.|Three are the gates to ruin of the self: desire, anger and greed.|https://www.holy-bhagavad-gita.org/chapter/16/verse/21
hinduism|Bhagavad Gita 17:15|Bhagavad Gita 17.15|İncitmeyen, doğru, hoş ve yararlı söz; sözün çilesi budur.|Words that cause no distress, that are true, pleasant and beneficial: this is the discipline of speech.|https://www.holy-bhagavad-gita.org/chapter/17/verse/15
hinduism|Rig Veda 1.164.46|Rig Veda 1.164.46|Hakikat birdir; bilgeler ona çeşitli adlar verir.|Truth is one; the wise call it by many names.|
taoism|Tao Te Ching 8|Tao Te Ching 8|En yüksek iyilik su gibidir; su her şeye yarar ve hiçbir şeyle yarışmaz.|The highest good is like water; water benefits all things and does not compete.|https://ctext.org/dao-de-jing
taoism|Tao Te Ching 9|Tao Te Ching 9|İş bitince çekil; göğün yolu budur.|Withdraw when the work is done: this is the way of heaven.|https://ctext.org/dao-de-jing
taoism|Tao Te Ching 11|Tao Te Ching 11|Otuz parmak bir göbekte birleşir; tekerleği işe yarar kılan ortadaki boşluktur.|Thirty spokes share one hub; it is the empty space that makes the wheel useful.|https://ctext.org/dao-de-jing
taoism|Tao Te Ching 24|Tao Te Ching 24|Parmak ucunda duran sağlam duramaz.|One who stands on tiptoe does not stand firm.|https://ctext.org/dao-de-jing
taoism|Tao Te Ching 33|Tao Te Ching 33|Başkalarını bilen akıllıdır; kendini bilen aydınlanmıştır. Başkalarını yenen güçlüdür; kendini yenen kudretlidir.|Knowing others is intelligence; knowing yourself is wisdom. Mastering others is strength; mastering yourself is true power.|https://ctext.org/dao-de-jing
taoism|Tao Te Ching 44|Tao Te Ching 44|Yetinmeyi bilen utanmaz; durmayı bilen tehlikeye düşmez.|Know contentment and you will not be disgraced; know when to stop and you will meet no danger.|https://ctext.org/dao-de-jing
taoism|Tao Te Ching 46|Tao Te Ching 46|Yetinmeyi bilmemekten büyük felaket yoktur.|There is no greater calamity than not knowing contentment.|https://ctext.org/dao-de-jing
taoism|Tao Te Ching 56|Tao Te Ching 56|Bilen konuşmaz, konuşan bilmez.|Those who know do not speak; those who speak do not know.|https://ctext.org/dao-de-jing
taoism|Tao Te Ching 63|Tao Te Ching 63|Zoru kolayken, büyüğü küçükken ele al.|Handle the difficult while it is easy; do the great while it is small.|https://ctext.org/dao-de-jing
taoism|Tao Te Ching 64|Tao Te Ching 64|Bin millik yolculuk tek bir adımla başlar.|A journey of a thousand miles begins with a single step.|https://ctext.org/dao-de-jing
taoism|Tao Te Ching 67|Tao Te Ching 67|Üç hazinem var: merhamet, ölçülülük ve öne geçmeye kalkmamak.|I have three treasures: compassion, frugality, and not daring to be first.|https://ctext.org/dao-de-jing
taoism|Tao Te Ching 76|Tao Te Ching 76|Katı ve sert olan ölümün, yumuşak ve esnek olan hayatın yoldaşıdır.|The hard and stiff are companions of death; the soft and supple are companions of life.|https://ctext.org/dao-de-jing
taoism|Tao Te Ching 78|Tao Te Ching 78|Dünyada sudan yumuşak bir şey yoktur, ama sertin üstesinden gelmekte ondan iyisi de yoktur.|Nothing in the world is softer than water, yet nothing is better at overcoming the hard.|https://ctext.org/dao-de-jing
taoism|Tao Te Ching 81|Tao Te Ching 81|Doğru sözler güzel değildir; güzel sözler doğru değildir.|True words are not beautiful; beautiful words are not true.|https://ctext.org/dao-de-jing
sikhism|Guru Granth Sahib, sayfa 1|Guru Granth Sahib, Ang 1|Tek bir Yaratıcı vardır; adı Hakikat'tir.|There is one Creator; Truth is the name.|https://www.sikhitothemax.org/ang?ang=1&source=G
sikhism|Guru Granth Sahib, sayfa 8|Guru Granth Sahib, Ang 8|Hava öğretmen, su baba, toprak yüce annedir.|Air is the teacher, water the father, and earth the great mother.|https://www.sikhitothemax.org/ang?ang=8&source=G
sikhism|Guru Granth Sahib, sayfa 62|Guru Granth Sahib, Ang 62|Hakikat yücedir, ama hakikatle yaşamak daha da yücedir.|Truth is high, but higher still is truthful living.|https://www.sikhitothemax.org/ang?ang=62&source=G
sikhism|Guru Granth Sahib, sayfa 466|Guru Granth Sahib, Ang 466|Benlik derin bir hastalıktır, ama ilacı da kendi içindedir.|Ego is a deep illness, yet its cure lies within it too.|https://www.sikhitothemax.org/ang?ang=466&source=G
sikhism|Guru Granth Sahib, sayfa 470|Guru Granth Sahib, Ang 470|Tatlılık ve alçakgönüllülük, bütün erdemlerin özüdür.|Sweetness and humility are the essence of all virtue.|https://www.sikhitothemax.org/ang?ang=470&source=G
sikhism|Guru Granth Sahib, sayfa 473|Guru Granth Sahib, Ang 473|Kralları doğuran kadına neden kötü denir?|Why call her bad, from whom kings are born?|https://www.sikhitothemax.org/ang?ang=473&source=G
sikhism|Guru Granth Sahib, sayfa 1245|Guru Granth Sahib, Ang 1245|Emeğiyle kazanıp elindekini paylaşan, doğru yolu bilir.|One who works for what they eat and shares what they have knows the true path.|https://www.sikhitothemax.org/ang?ang=1245&source=G
sikhism|Guru Granth Sahib, sayfa 1299|Guru Granth Sahib, Ang 1299|Kimse düşmanım değil, kimse yabancı değil; herkesle iyi geçinirim.|No one is my enemy, and no one is a stranger; I get along with everyone.|https://www.sikhitothemax.org/ang?ang=1299&source=G
sikhism|Guru Granth Sahib, sayfa 1349 (Kabir)|Guru Granth Sahib, Ang 1349 (Kabir)|Bütün insanlar aynı ışıktan doğdu; o hâlde kim iyi, kim kötü?|From the one Light the whole world came; so who is good, and who is bad?|https://www.sikhitothemax.org/ang?ang=1349&source=G
sikhism|Guru Granth Sahib, sayfa 1378 (Ferid)|Guru Granth Sahib, Ang 1378 (Farid)|Sana vurana sen vurma; ayağını öp ve evine dön.|Do not strike back at those who strike you; kiss their feet and go home.|https://www.sikhitothemax.org/ang?ang=1378&source=G
sikhism|Guru Granth Sahib, sayfa 1384 (Ferid)|Guru Granth Sahib, Ang 1384 (Farid)|Kimseye tek bir kırıcı söz söyleme; Hakikat herkesin içindedir.|Do not utter a single harsh word; the True One dwells in everyone.|https://www.sikhitothemax.org/ang?ang=1384&source=G
sikhism|Akal Ustat (Guru Gobind Singh)|Akal Ustat (Guru Gobind Singh)|Bütün insanlığı tek bir halk olarak bil.|Recognise the whole human race as one.|
sikhism|Ardas|Ardas|Nanak, Adınla gönüller hep yüksek olsun; Senin isteğinle herkes iyilik bulsun.|Nanak, through the Name may spirits ever rise; by Your will, may all be blessed.|
"""#
}
