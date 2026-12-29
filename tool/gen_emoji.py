"""Salin emoji 3D Fluent (MIT, Microsoft) untuk gaya ikon "Emoji 3D".

Sumber: paket npm @lobehub/fluent-emoji-3d (berkas .webp 256px, nama = kode
Unicode). Cara pakai:
  npm pack @lobehub/fluent-emoji-3d && tar xzf lobehub-fluent-emoji-3d-*.tgz
  python3 tool/gen_emoji.py package/assets
"""
import shutil
import sys
from pathlib import Path

# kunci ikon aplikasi -> emoji
EMOJI = {
    'food': '🍲', 'pizza': '🍕', 'noodle': '🍜', 'burger': '🍔', 'coffee': '☕',
    'cook': '🍳', 'cart': '🛒', 'store': '🏪', 'bus': '🚌', 'car': '🚗',
    'motor': '🏍️', 'train': '🚆', 'taxi': '🚕', 'fuel': '⛽', 'plane': '✈️',
    'home': '🏠', 'receipt': '🧾', 'bolt': '⚡', 'water': '💧', 'wifi': '📶',
    'phone': '📱', 'tv': '📺', 'tools': '🛠️', 'film': '🎬', 'popcorn': '🍿',
    'music': '🎵', 'game': '🎮', 'health': '🩺', 'pill': '💊', 'aid': '⛑️',
    'shirt': '👕', 'cosmetic': '💄', 'cut': '✂️', 'edu': '🎓', 'baby': '👶',
    'paw': '🐾', 'gym': '🏋️', 'gift': '🎁', 'plant': '🪴', 'shield': '🛡️',
    'umbrella': '☂️', 'dots': '🧩', 'brief': '💼', 'coins': '💰',
    'trend': '📈', 'wallet': '👛', 'piggy': '🐷', 'cash': '💵', 'card': '💳',
    'bank': '🏦', 'handcoins': '💸', 'handshake': '🤝', 'rocket': '🚀',
    'medal': '🏅', 'crown': '👑', 'flag': '🚩', 'book': '📒', 'books': '📚',
    'repeat': '🔁', 'tag': '🏷️', 'star': '⭐', 'target': '🎯', 'swap': '🔄',
    'cal': '📅', 'calcheck': '🗓️', 'user': '🙂', 'layers': '🗂️',
    'chart': '📊', 'pie': '🥧', 'bar': '📊', 'bulb': '💡', 'gear': '⚙️',
    'grid': '🔲', 'bell': '🔔', 'lock': '🔒', 'eye': '👀', 'sun': '☀️',
    'vibrate': '📳', 'csv': '📄', 'export': '📤', 'restore': '📥',
    'bookmark': '🔖', 'archive': '🗃️', 'list': '📋', 'ewallet': '📲',
    'paylater': '⏳', 'coin': '🪙', 'mosque': '🕌', 'scan': '🔍',
    'camera': '📷', 'finger': '👆', 'percent': '💯', 'pdf': '📑',
    'import': '📥', 'split': '🍰', 'hash': '#️⃣', 'image': '🖼️',
    'sparkle': '✨', 'fx': '💱', 'clock': '⏰', 'invest': '💹',
    'shop': '🛍️', 'nospend': '🙅', 'quick': '⚡', 'credit': '💳',
    'vault': '🔐', 'trophy': '🏆', 'people': '👨‍👩‍👧', 'snack': '🍪',
    'drink': '🧃', 'galon': '🚰', 'gas': '🔥', 'parking': '🅿️',
    'toll': '🛣️', 'engine': '🔧', 'tire': '🛞', 'sofa': '🛋️',
    'student': '🧑‍🎓', 'bookopen': '📖', 'print': '🖨️', 'doctor': '🧑‍⚕️',
    'package': '📦', 'party': '🎉', 'charity': '💝', 'teach': '🧑‍🏫',
    'gauge': '⏲️', 'sync': '🔄', 'idcard': '🪪', 'fire': '🔥',
    'scales': '⚖️', 'warn': '⚠️', 'excel': '📗', 'trash': '🗑️',
    'seal': '✅', 'lockkey': '🔑',
    # v1.18
    'rice': '🍚', 'veggie': '🥕', 'egg': '🥚', 'fish': '🐟', 'bread': '🍞',
    'cake': '🎂', 'icecream': '🍦', 'fruit': '🍊', 'bowl': '🍛',
    'coffeebean': '🫘', 'wine': '🍷', 'cigarette': '🚬', 'cloud': '☁️',
    'bicycle': '🚲', 'cyclist': '🚴', 'run': '🏃', 'soccer': '⚽',
    'swim': '🏊', 'shower': '🚿', 'bath': '🛁', 'spray': '🧴',
    'dropper': '🧼', 'hairdryer': '💇', 'tooth': '🪥', 'lotus': '🪷',
    'laundry': '🫧', 'basket': '🧺', 'broom': '🧹', 'tissue': '🧻',
    'hanger': '🧵', 'robot': '🤖', 'app': '📲', 'stream': '🎞️',
    'headphones': '🎧', 'mic': '🎤', 'guitar': '🎸', 'ticket': '🎟️',
    'withdraw': '🏧', 'sim': '📶', 'signal': '📡', 'sneaker': '👟',
    'handbag': '👜', 'dress': '👗', 'cap': '🧢', 'glasses': '👓',
    'hospital': '🏥', 'syringe': '💉', 'bandaid': '🩹', 'bed': '🛏️',
    'suitcase': '🧳', 'mountain': '⛰️', 'tent': '⛺', 'stroller': '🍼',
    'toy': '🧸', 'bone': '🦴', 'dog': '🐶', 'cat': '🐱', 'cow': '🐄',
    'laptop': '💻', 'lamp': '💡', 'hammer': '🔨', 'paint': '🖌️',
    'palette': '🎨', 'key': '🔑', 'plug': '🔌', 'newspaper': '📰',
    'pencil': '✏️', 'backpack': '🎒', 'truck': '🚚', 'boat': '⛴️',
    'scooter': '🛵', 'oil': '🛢️', 'building': '🏢', 'pray': '🤲',
    'stamp': '📮', 'invoice': '📃', 'diamond': '💎', 'watch': '⌚',
    'heart': '❤️', 'leaf': '🍃', 'brain': '🧠', 'hourglass': '⌛',
    'bag': '🛍️', 'camera2': '📸',
    # v1.25: pasangan ikon buatan sendiri
    'ojek': '🛵', 'token': '🔌', 'amplop': '🧧', 'ketupat': '🌙',
    'arisan': '🎲', 'asisten': '💬',
    # v1.46
    'megaphone': '📣',
    # v1.86
    'satay': '🍢', 'friedshrimp': '🍤', 'pancake': '🥞', 'shrimp': '🦐',
    'sushi': '🍣', 'candy': '🍬', 'salad': '🥗', 'chili': '🌶️', 'boba': '🧋',
    'tea': '🍵', 'bento': '🍱', 'watermelon': '🍉', 'chicken': '🐔',
    'toolbox': '🧰', 'battery': '🔋', 'metro': '🚇', 'bajaj': '🛺',
    'kickscooter': '🛴', 'toilet': '🚽', 'window': '🪟', 'door': '🚪',
    'brick': '🧱', 'blood': '🩸', 'wheelchair': '🦽', 'mask': '😷',
    'ferris': '🎡', 'beach': '🏖️', 'museum': '🏛️', 'theater': '🎭',
    'chess': '♟️', 'fireworks': '🎆', 'jacket': '🧥', 'socks': '🧦',
    'heels': '👠', 'tie': '👔', 'badminton': '🏸', 'basketball': '🏀',
    'golf': '⛳', 'tennis': '🎾', 'diving': '🤿', 'martial': '🥋',
    'microscope': '🔬', 'piano': '🎹', 'balloon': '🎈', 'rabbit': '🐰',
    'turtle': '🐢', 'bird': '🐦', 'ring': '💍', 'wheat': '🌾', 'globe': '🌍',
    'christmas': '🎄', 'lantern': '🏮', 'church': '⛪', 'beads': '📿',
    'candle': '🕯️', 'tractor': '🚜', 'goat': '🐐', 'yarn': '🧶',
    'bouquet': '💐', 'ambulance': '🚑', 'temple': '🛕', 'loveletter': '💌',
    'razor': '🪒', 'horse': '🐴', 'chocolate': '🍫', 'corn': '🌽', 'dove': '🕊️',
}


def code(e: str) -> str:
    return '-'.join(f'{ord(ch):x}' for ch in e)


def find(src: Path, e: str) -> Path | None:
    for c in (code(e), code(e.replace('️', '')), code(e) + '-fe0f'):
        p = src / f'{c}.webp'
        if p.exists():
            return p
    return None


def main():
    src = Path(sys.argv[1])
    out = Path(__file__).resolve().parent.parent / 'assets' / 'emoji'
    out.mkdir(parents=True, exist_ok=True)
    missing = []
    for key, e in EMOJI.items():
        p = find(src, e)
        if p is None:
            missing.append((key, e))
            continue
        shutil.copyfile(p, out / f'{key}.webp')
    if missing:
        print('TIDAK ADA:', missing)
        sys.exit(1)
    print(f'{len(EMOJI)} emoji disalin ke {out}')


if __name__ == '__main__':
    main()
