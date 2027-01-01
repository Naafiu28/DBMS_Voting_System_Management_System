// The same invented data as sql/03_history.sql and sql/07_demo.sql, for the
// page on GitHub Pages. A test compares the two, so they can't drift apart.

export const DEPARTMENTS = [
  ['BBA', 'Business Administration'],
  ['CE', 'Civil Engineering'],
  ['CSE', 'Computer Science and Engineering'],
  ['ECO', 'Economics'],
  ['EEE', 'Electrical and Electronic Engineering'],
];

export const SYMBOLS = [
  ['backpack', 'Backpack'],
  ['bell', 'Bell'],
  ['bulb', 'Light bulb'],
  ['camera', 'Camera'],
  ['cup', 'Teacup'],
  ['glasses', 'Glasses'],
  ['headphones', 'Headphones'],
  ['key', 'Key'],
  ['pencil', 'Pencil'],
  ['plane', 'Paper plane'],
];

export const OFFICERS = [
  ['admin', 'Chief Election Officer', true, 'admin123'],
  ['officer', 'Polling Officer', false, 'officer123'],
];

// Student ID, name, department. The number of a student is the place in this list.
export const STUDENTS = [
  ['011221001', 'Sadia Islam', 'CSE'],
  ['011221002', 'Imran Hossain', 'EEE'],
  ['011221003', 'Nusrat Jahan', 'BBA'],
  ['011221004', 'Arif Mahmud', 'CSE'],
  ['011221005', 'Tasnima Akter', 'CE'],
  ['011221006', 'Shakib Al Mamun', 'ECO'],
  ['011221007', 'Aisha Rahman', 'CSE'],
  ['011221008', 'Rafiqul Islam', 'EEE'],
  ['011221009', 'Mehedi Hasan', 'BBA'],
  ['011221010', 'Nadia Karim', 'CSE'],
  ['011221011', 'Tanvir Ahmed', 'CE'],
  ['011221012', 'Farhana Akter', 'CSE'],
  ['011221013', 'Sajid Hossain', 'ECO'],
  ['011221014', 'Sharmin Sultana', 'CSE'],
  ['011221015', 'Mahmudul Karim', 'EEE'],
  ['011221016', 'Rezaul Haque', 'BBA'],
  ['011221017', 'Tahmina Begum', 'ECO'],
  ['011221018', 'Jannatul Ferdous', 'CSE'],
  ['011221019', 'Kamrul Hasan', 'CE'],
  ['011221020', 'Sumaiya Khan', 'CSE'],
  ['011221021', 'Rakib Uddin', 'EEE'],
  ['011221022', 'Lamia Chowdhury', 'BBA'],
  ['011221023', 'Sabbir Alam', 'CSE'],
  ['011221024', 'Anika Das', 'ECO'],
  ['011221025', 'Nayeem Sarker', 'CE'],
  ['011221026', 'Raisa Kabir', 'CSE'],
  ['011221027', 'Fahim Talukder', 'EEE'],
  ['011221028', 'Maliha Siddique', 'BBA'],
  ['011221029', 'Zahid Bhuiyan', 'CSE'],
  ['011221030', 'Puja Saha', 'ECO'],
  ['011221031', 'Ashraful Mia', 'CE'],
  ['011221032', 'Fariha Noor', 'CSE'],
  ['011221033', 'Shahriar Kabir Rumi', 'EEE'],
  ['011221034', 'Samira Haque', 'BBA'],
  ['011221035', 'Tawsif Rahman', 'CSE'],
  ['011221036', 'Moumita Roy', 'ECO'],
  ['011221037', 'Raihan Chowdhury', 'CE'],
  ['011221038', 'Nabila Hossain', 'CSE'],
  ['011221039', 'Partha Barua', 'EEE'],
  ['011221040', 'Ritu Akter', 'BBA'],
  ['011221041', 'Nafis Iqbal Mahmud', 'CSE'],
  ['011221042', 'Shaila Parvin', 'ECO'],
  ['011221043', 'Rifat Khan', 'CE'],
  ['011221044', 'Ishrat Zaman', 'CSE'],
  ['011221045', 'Dipto Das', 'EEE'],
  ['011221046', 'Humaira Islam', 'BBA'],
  ['011221047', 'Sohel Rana Mridha', 'CSE'],
  ['011221048', 'Afsana Mim', 'ECO'],
  ['011221049', 'Habibur Rahman Sujon', 'CE'],
  ['011221050', 'Zarin Tasnim', 'CSE'],
  ['011221051', 'Anik Chakma', 'EEE'],
  ['011221052', 'Mahbuba Alam', 'BBA'],
  ['011221053', 'Ridwan Ahmed', 'CSE'],
  ['011221054', 'Sraboni Dey', 'ECO'],
  ['011221055', 'Adnan Siddique', 'CE'],
  ['011221056', 'Tanjila Haque', 'CSE'],
  ['011221057', 'Jubayer Hossain', 'EEE'],
  ['011221058', 'Rubaiya Karim', 'BBA'],
  ['011221059', 'Shafin Ahmed Joy', 'CSE'],
  ['011221060', 'Priyanka Roy', 'ECO'],
  ['011221061', 'Tareq Bhuiyan', 'CE'],
  ['011221062', 'Nishat Anjum', 'CSE'],
  ['011221063', 'Yasin Arafat Emon', 'EEE'],
  ['011221064', 'Orpa Sarker', 'BBA'],
  ['011221065', 'Abir Talukder', 'CSE'],
  ['011221066', 'Mithila Sen', 'ECO'],
  ['011221067', 'Farhan Uddin', 'CE'],
  ['011221068', 'Tania Sultana', 'CSE'],
  ['011221069', 'Alvi Rahman', 'EEE'],
  ['011221070', 'Rumana Yasmin', 'BBA'],
  ['011221071', 'Ishraq Karim', 'CSE'],
  ['011221072', 'Samiul Basir', 'ECO'],
];
export const NOT_CHECKED = [6, 67, 72];

// Each line: position, then [symbol, student number, pledge, papers in the box].
// The papers say how many, never whose.
export const LAST_YEAR = {
  stayedHome: [5, 21, 29, 41, 58],
  papers: [
    ['President', 3, [
      ['cup', 14, 'Longer canteen hours and a quiet study room in every building.', 27],
      ['plane', 15, 'Repair the lab equipment first, then buy new.', 24],
    ]],
    ['Vice president', 4, [
      ['camera', 16, 'A career fair every term.', 25],
      ['bell', 17, 'Evening buses for students with late classes.', 25],
    ]],
    ['General secretary', 4, [
      ['bulb', 18, 'A written answer to every complaint within a week.', 31],
      ['backpack', 19, 'One calendar for every club and every exam.', 19],
    ]],
  ],
};

export const THIS_YEAR = {
  voted: [1, 2, 3, 4, 7, 9, 12, 14, 17, 19, 22, 24, 27, 29, 32, 34, 37, 39, 42, 44, 47, 49, 52, 54, 57, 59, 62, 64, 69],
  papers: [
    ['President', 2, [
      ['pencil', 7, 'Library labs open all night, paid research work, and every club budget in public.', 11],
      ['plane', 8, 'More shuttle routes, money for hackathons, and a counsellor on campus every day.', 10],
      ['key', 9, 'Mentors from industry, and real help with finding an internship.', 6],
    ]],
    ['Vice president', 2, [
      ['headphones', 10, 'A student portal anyone can improve, and faster help from the IT desk.', 14],
      ['bulb', 11, 'Shaded walkways between buildings, and sports grounds that get repaired.', 13],
    ]],
    ['General secretary', 2, [
      ['glasses', 12, 'Council minutes online every week, with every expense listed.', 16],
      ['bell', 13, 'A student poll every month and a town hall every term.', 11],
    ]],
  ],
};
